-- ***************************************************************************
--                          Ada Empires - Human_Main
--
--           Copyright (C) 2026 By Ulrik Hørlyk Hjort
--
-- Permission is hereby granted, free of charge, to any person obtaining
-- a copy of this software and associated documentation files (the
-- "Software"), to deal in the Software without restriction, including
-- without limitation the rights to use, copy, modify, merge, publish,
-- distribute, sublicense, and/or sell copies of the Software, and to
-- permit persons to whom the Software is furnished to do so, subject to
-- the following conditions:
--
-- The above copyright notice and this permission notice shall be
-- included in all copies or substantial portions of the Software.
--
-- THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
-- EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
-- MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
-- NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE
-- LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION
-- OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION
-- WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
-- ***************************************************************************

with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
--  Automated "human player" test.
--
--  A randomized monkey plays the human slot through the same rules entry
--  points the user interface uses (moving, attacking, founding, terrain
--  work, go-to, exploring, caravans, upgrades, ships, production, buying,
--  tile picking, taxes, revolutions, diplomacy, save/load), while the AI
--  and barbarians play normally.  After every turn a set of invariants on
--  the game state is checked.
--
--  Usage: human_main <turns> <seed> [CONTINENTS|ISLANDS|PANGAEA] [SMALL|..]

with Ada.Text_IO; use Ada.Text_IO;
with Ada.Command_Line;
with Ada.Numerics.Discrete_Random;
with Ada.Streams.Stream_IO;
with Ada.Directories;
with Civ_Types; use Civ_Types;
with Rules; use Rules;
with World; use World;
with Logic; use Logic;
with AI;
with Setup;
with Game_Flow;
with Test_Paths;
with Advisors;

procedure Human_Main is

   subtype Die is Integer range 0 .. 9_999;
   package R is new Ada.Numerics.Discrete_Random (Die);
   Gen : R.Generator;

   function Roll (N : Positive) return Natural is
   begin
      return R.Random (Gen) mod N;
   end Roll;

   function Pct (P : Natural) return Boolean is (Roll (100) < P);

   Turns  : Natural := 300;
   Seed   : Integer := 1;
   Failed : Natural := 0;

   --  statistics about what the monkey managed to do
   type Action is
     (Found, Work, Moved_A, Attacked, Wars, Gotos, Explores, Upgrades,
      Loads, Routes, Wonders_Helped, Productions, Buys, Tiles, Revolutions,
      Trades, Gifts, Tributes, Ceasefires, Peaces, Saves, Questions,
      Queued, Celebrations, Missions, Flights, Air_Strikes, Nukes, Landings,
      Cleanups);
   Count : array (Action) of Natural := (others => 0);

   ------------------------------------------------------------------
   --  Callbacks the UI would normally provide
   ------------------------------------------------------------------
   function Ask_CB (Q : String) return Boolean is
      pragma Unreferenced (Q);
   begin
      Count (Questions) := Count (Questions) + 1;
      return Pct (50);
   end Ask_CB;

   procedure Notify_CB (Text : String) is null;

   function Caravan_CB
     (U : Unit_Id; C : City_Id; Can_Route, Can_Wonder : Boolean)
      return Natural
   is
      pragma Unreferenced (U, C);
   begin
      if Can_Wonder and then Pct (60) then
         Count (Wonders_Helped) := Count (Wonders_Helped) + 1;
         return 2;
      elsif Can_Route and then Pct (80) then
         Count (Routes) := Count (Routes) + 1;
         return 1;
      end if;
      return 0;
   end Caravan_CB;

   function Diplomat_CB (U : Unit_Id; C : City_Id) return Natural is
   begin
      for Try in 1 .. 10 loop
         declare
            A : constant Spy_Action := Spy_Action'Val (Roll (5));
         begin
            if Can_Spy (U, C, A) then
               Count (Missions) := Count (Missions) + 1;
               return Spy_Action'Pos (A) + 1;
            end if;
         end;
      end loop;
      return 0;
   end Diplomat_CB;

   ------------------------------------------------------------------
   --  Invariants
   ------------------------------------------------------------------
   procedure Fail (Msg : String) is
   begin
      Failed := Failed + 1;
      if Failed <= 20 then
         Put_Line ("INVARIANT FAILED (turn" & G.Turn'Image & "): " & Msg);
      end if;
   end Fail;

   procedure Check_Invariants is
      Seen : array (Unit_Index) of Natural := (others => 0);
   begin
      --  tile unit lists
      for X in 0 .. Map_W - 1 loop
         for Y in 0 .. Map_H - 1 loop
            declare
               Cur   : Unit_Id := G.Map (X, Y).Units;
               Owner : Player_Id := No_Player;
               Guard : Natural := 0;
            begin
               while Cur /= No_Unit loop
                  Guard := Guard + 1;
                  if Guard > Max_Units then
                     Fail ("cycle in unit list at" & X'Image & Y'Image);
                     exit;
                  end if;
                  if not G.Units (Cur).Alive then
                     Fail ("dead unit" & Cur'Image & " in tile list");
                  end if;
                  if G.Units (Cur).X /= X or else G.Units (Cur).Y /= Y then
                     Fail ("unit" & Cur'Image & " listed on wrong tile");
                  end if;
                  if Owner = No_Player then
                     Owner := G.Units (Cur).Owner;
                  elsif Owner /= G.Units (Cur).Owner then
                     Fail ("two owners on tile" & X'Image & Y'Image);
                  end if;
                  Seen (Cur) := Seen (Cur) + 1;
                  Cur := G.Units (Cur).Next;
               end loop;
               if Owner /= No_Player and then G.Map (X, Y).City /= No_City
                 and then G.Cities (G.Map (X, Y).City).Owner /= Owner
               then
                  Fail ("foreign units inside city " & City_Name
                        (G.Map (X, Y).City));
               end if;
               if G.Map (X, Y).City /= No_City
                 and then (not G.Cities (G.Map (X, Y).City).Alive
                           or else G.Cities (G.Map (X, Y).City).X /= X
                           or else G.Cities (G.Map (X, Y).City).Y /= Y)
               then
                  Fail ("stale city reference on tile" & X'Image & Y'Image);
               end if;
            end;
         end loop;
      end loop;

      --  units
      for U in Unit_Index loop
         declare
            UR : Unit_Rec renames G.Units (U);
         begin
            if UR.Alive then
               if Seen (U) /= 1 then
                  Fail ("unit" & U'Image & " appears" & Seen (U)'Image
                        & " times in tile lists");
               end if;
               if UR.HP < 1 or else UR.HP > Max_HP (UR.Kind) then
                  Fail ("unit" & U'Image & " has HP" & UR.HP'Image);
               end if;
               if UR.Moves < 0 then
                  Fail ("unit" & U'Image & " has negative moves");
               end if;
               if UR.Home /= No_City and then not G.Cities (UR.Home).Alive
               then
                  Fail ("unit" & U'Image & " supported by a dead city");
               end if;
               if UR.Carried_By /= No_Unit then
                  declare
                     S : Unit_Rec renames G.Units (UR.Carried_By);
                  begin
                     if not S.Alive or else not Is_Ship (UR.Carried_By)
                       or else not Carries (S.Kind, UR.Kind)
                       or else S.X /= UR.X or else S.Y /= UR.Y
                     then
                        Fail ("unit" & U'Image & " carried by a bad ship");
                     end if;
                  end;
               end if;
               if Is_Ship (U) then
                  if Cargo_Count (U) > Unit_Table (UR.Kind).Capacity then
                     Fail ("ship" & U'Image & " overloaded");
                  end if;
                  if G.Map (UR.X, UR.Y).Terrain /= Ocean
                    and then (G.Map (UR.X, UR.Y).City = No_City
                              or else G.Cities (G.Map (UR.X, UR.Y).City).Owner
                                /= UR.Owner)
                  then
                     Fail ("ship" & U'Image & " stranded on land");
                  end if;
               elsif Is_Air (U) then
                  if UR.Fuel_Used >= Unit_Table (UR.Kind).Fuel then
                     Fail ("aircraft" & U'Image & " out of fuel but alive");
                  end if;
               elsif G.Map (UR.X, UR.Y).Terrain = Ocean
                 and then UR.Carried_By = No_Unit
               then
                  Fail ("land unit" & U'Image & " swimming at"
                        & UR.X'Image & UR.Y'Image);
               end if;
               if not G.Players (UR.Owner).Alive then
                  Fail ("unit" & U'Image & " of a dead player");
               end if;
            end if;
         end;
      end loop;

      --  cities and worked tiles
      for C in City_Index loop
         declare
            CR : City_Rec renames G.Cities (C);
            Workers : Natural := 0;
         begin
            if CR.Alive then
               if G.Map (CR.X, CR.Y).City /= C then
                  Fail ("city " & City_Name (C) & " not on its tile");
               end if;
               if CR.Size < 1 then
                  Fail ("city " & City_Name (C) & " has size 0");
               end if;
               if not CR.Worked (1) then
                  Fail ("city " & City_Name (C) & " centre not worked");
               end if;
               for I in 2 .. Num_Radius loop
                  if CR.Worked (I) then
                     Workers := Workers + 1;
                     if not On_Map (City_Tile_Y (C, I))
                       or else G.Map (City_Tile_X (C, I), City_Tile_Y (C, I))
                                 .Worked_By /= C
                     then
                        Fail ("city " & City_Name (C)
                              & " works a tile it does not own");
                     end if;
                  end if;
               end loop;
               if Workers + CR.Entertainers /= CR.Size then
                  Fail ("city " & City_Name (C) & " citizens" & Workers'Image
                        & " +" & CR.Entertainers'Image & " /= size"
                        & CR.Size'Image);
               end if;
               if not G.Players (CR.Owner).Alive then
                  Fail ("city " & City_Name (C) & " owned by a dead player");
               end if;
            end if;
         end;
      end loop;
      for X in 0 .. Map_W - 1 loop
         for Y in 0 .. Map_H - 1 loop
            declare
               C : constant City_Id := G.Map (X, Y).Worked_By;
            begin
               if C /= No_City and then not G.Cities (C).Alive then
                  Fail ("tile worked by a dead city");
               end if;
            end;
         end loop;
      end loop;

      --  players
      for P in 1 .. G.Num_Players loop
         if G.Players (P).Gold < 0 then
            Fail (Civ_Name (P) & " has negative gold");
         end if;
         for Q in 1 .. G.Num_Players loop
            if G.Players (P).Alive and then G.Players (Q).Alive
              and then G.Players (P).Relations (Q)
                /= G.Players (Q).Relations (P)
            then
               Fail ("asymmetric relations " & Civ_Name (P) & "/"
                     & Civ_Name (Q));
            end if;
            if abs G.Players (P).Attitude (Q) > 100 then
               Fail ("attitude out of range");
            end if;
         end loop;
         if G.Players (P).Tax + G.Players (P).Lux > 10 then
            Fail (Civ_Name (P) & " tax + lux > 100%");
         end if;
      end loop;
   end Check_Invariants;

   ------------------------------------------------------------------
   --  The monkey
   ------------------------------------------------------------------
   procedure Try_Move (U : Unit_Id; DX, DY : Integer) is
      NX : constant Integer := G.Units (U).X + DX;
      NY : constant Integer := G.Units (U).Y + DY;
      Res : Move_Result;
   begin
      if G.Units (U).Order in Go_To | Explore | Auto_Work then
         G.Units (U).Order := No_Order;
      end if;
      Res := Move (U, NX, NY);
      if Res = Need_War and then Pct (5) then
         Declare_War (Human, Tile_Owner (NX, NY));
         Count (Wars) := Count (Wars) + 1;
         Res := Move (U, NX, NY);
      end if;
      case Res is
         when Moved => Count (Moved_A) := Count (Moved_A) + 1;
         when Attacked_Won | Attacked_Lost | Captured =>
            Count (Attacked) := Count (Attacked) + 1;
         when others => null;
      end case;
   end Try_Move;

   function Random_Explored_Tile (X, Y : out Integer) return Boolean is
   begin
      for Try in 1 .. 50 loop
         X := Roll (Map_W);
         Y := Roll (Map_H);
         if Explored (Human, X, Y) then
            return True;
         end if;
      end loop;
      return False;
   end Random_Explored_Tile;

   --  Aircraft: fly around, strike what is in reach, usually come home.
   procedure Play_Aircraft (U : Unit_Id) is
      UR    : Unit_Rec renames G.Units (U);
      Steps : constant Natural := Roll (Integer'Max (1, Full_Moves (U) / 6));
      R     : Move_Result;
   begin
      Count (Flights) := Count (Flights) + 1;
      for I in 1 .. Steps loop
         exit when not UR.Alive or else UR.Moves <= 0;
         declare
            D  : constant Positive := Roll (8) + 1;
            NX : constant Integer := UR.X + Dir_DX (D);
            NY : constant Integer := UR.Y + Dir_DY (D);
         begin
            if On_Map (NY) then
               --  strike anything hostile next to us
               for E in 1 .. 8 loop
                  declare
                     EX : constant Integer := Wrap_X (UR.X + Dir_DX (E));
                     EY : constant Integer := UR.Y + Dir_DY (E);
                  begin
                     if On_Map (EY) and then G.Map (EX, EY).Units /= No_Unit
                       and then Tile_Owner (EX, EY) /= Human
                       and then (At_War (Human, Tile_Owner (EX, EY))
                                 or else UR.Kind = Nuclear)
                       and then (UR.Kind /= Nuclear or else Pct (30))
                       and then Pct (60)
                     then
                        if not At_War (Human, Tile_Owner (EX, EY)) then
                           Declare_War (Human, Tile_Owner (EX, EY));
                           Count (Wars) := Count (Wars) + 1;
                        end if;
                        R := Move (U, EX, EY);
                        if R = Nuked then
                           Count (Nukes) := Count (Nukes) + 1;
                        elsif R in Attacked_Won | Attacked_Lost then
                           Count (Air_Strikes) := Count (Air_Strikes) + 1;
                        end if;
                        exit;
                     end if;
                  end;
               end loop;
               exit when not UR.Alive or else UR.Moves <= 0;
               R := Move (U, NX, NY);
            end if;
         end;
      end loop;
      if UR.Alive and then Pct (90) then
         declare
            C : constant City_Id := Nearest_City (Human, UR.X, UR.Y);
            Ship : constant Unit_Id :=
              Free_Ship_At (Human, UR.X, UR.Y, For_Air => True);
         begin
            if Ship /= No_Unit and then UR.Carried_By = No_Unit then
               UR.Carried_By := Ship;
               Count (Landings) := Count (Landings) + 1;
            elsif C /= No_City then
               UR.Order := Go_To;
               UR.Goto_X := G.Cities (C).X;
               UR.Goto_Y := G.Cities (C).Y;
               Do_Goto (U);
               if UR.Alive and then At_Base (U) then
                  Count (Landings) := Count (Landings) + 1;
               end if;
            end if;
         end;
      end if;
   end Play_Aircraft;

   procedure Play_Unit (U : Unit_Id) is
      UR : Unit_Rec renames G.Units (U);
      D  : constant Positive := Roll (8) + 1;
      X, Y : Integer;
   begin
      if not UR.Alive or else UR.Moves <= 0 then
         return;
      end if;
      if Is_Air (U) then
         Play_Aircraft (U);
         return;
      end if;
      case UR.Kind is
         when Settlers =>
            if (City_Count (Human) = 0 or else Pct (45)) and then Can_Found (U)
            then
               Found_City (U);
               Count (Found) := Count (Found) + 1;
            elsif Pct (40) then
               declare
                  O : constant Work_Order :=
                    Work_Order'Val (Work_Order'Pos (Work_Order'First)
                                    + Roll (Work_Order'Pos (Work_Order'Last)
                                            - Work_Order'Pos (Work_Order'First)
                                            + 1));
               begin
                  if Can_Work (U, Clean_Up) then
                     Start_Work (U, Clean_Up);
                     Count (Cleanups) := Count (Cleanups) + 1;
                  elsif Can_Work (U, O) then
                     Start_Work (U, O);
                     Count (Work) := Count (Work) + 1;
                  end if;
               end;
            elsif Pct (20) then
               UR.Order := Auto_Work;
               Auto_Work_Step (U);
            else
               Try_Move (U, Dir_DX (D), Dir_DY (D));
            end if;
         when Diplomat | Spy =>
            declare
               Best : City_Id := No_City;
               BD   : Natural := Natural'Last;
            begin
               for C in City_Index loop
                  if G.Cities (C).Alive and then G.Cities (C).Owner /= Human
                    and then Explored (Human, G.Cities (C).X, G.Cities (C).Y)
                    and then Dist (UR.X, UR.Y, G.Cities (C).X,
                                   G.Cities (C).Y) < BD
                  then
                     BD := Dist (UR.X, UR.Y, G.Cities (C).X, G.Cities (C).Y);
                     Best := C;
                  end if;
               end loop;
               if Best = No_City then
                  Try_Move (U, Dir_DX (D), Dir_DY (D));
               elsif BD <= 1 then
                  Try_Move (U, Delta_X (UR.X, G.Cities (Best).X),
                            G.Cities (Best).Y - UR.Y);
               else
                  UR.Order := Go_To;
                  UR.Goto_X := G.Cities (Best).X;
                  UR.Goto_Y := G.Cities (Best).Y;
                  Do_Goto (U);
               end if;
            end;
         when Caravan =>
            --  head for a random city, or use the one we are in
            if City_At (UR.X, UR.Y) /= No_City and then Pct (50) then
               declare
                  Done : constant Boolean :=
                    Caravan_Arrives (U, City_At (UR.X, UR.Y));
                  pragma Unreferenced (Done);
               begin
                  null;
               end;
            else
               for C in City_Index loop
                  if G.Cities (C).Alive and then Pct (5) then
                     UR.Order := Go_To;
                     UR.Goto_X := G.Cities (C).X;
                     UR.Goto_Y := G.Cities (C).Y;
                     Do_Goto (U);
                     Count (Gotos) := Count (Gotos) + 1;
                     exit;
                  end if;
               end loop;
            end if;
         when others =>
            --  keep one defender at home, like a sensible player
            declare
               C : constant City_Id := City_At (UR.X, UR.Y);
               Mil : Natural := 0;
               Cur : Unit_Id;
            begin
               if C /= No_City and then Is_Military (U)
                 and then not Is_Ship (U)
               then
                  Cur := G.Map (UR.X, UR.Y).Units;
                  while Cur /= No_Unit loop
                     if Is_Military (Cur) and then not Is_Ship (Cur) then
                        Mil := Mil + 1;
                     end if;
                     Cur := G.Units (Cur).Next;
                  end loop;
                  if Mil <= 1 then
                     if Can_Upgrade (U) then
                        Upgrade (U);
                        Count (Upgrades) := Count (Upgrades) + 1;
                     end if;
                     Fortify (U);
                     return;
                  end if;
               end if;
            end;
            if Can_Upgrade (U) and then Pct (50) then
               Upgrade (U);
               Count (Upgrades) := Count (Upgrades) + 1;
               return;
            end if;
            if Is_Ship (U) and then City_At (UR.X, UR.Y) /= No_City
              and then Cargo_Count (U) = 0 and then Pct (70)
            then
               return;   --  wait in port for passengers
            end if;
            if not Is_Ship (U) and then Free_Ship_At (Human, UR.X, UR.Y)
                                        /= No_Unit
              and then UR.Carried_By = No_Unit and then Pct (60)
            then
               UR.Carried_By := Free_Ship_At (Human, UR.X, UR.Y);
               UR.Order := Sentry;
               Count (Loads) := Count (Loads) + 1;
               return;
            end if;
            case Roll (10) is
               when 0 =>
                  Fortify (U);
               when 1 =>
                  UR.Order := Sentry;
               when 2 =>
                  UR.Order := Explore;
                  if not Explore_Step (U) and then UR.Alive then
                     UR.Order := No_Order;
                  end if;
                  Count (Explores) := Count (Explores) + 1;
               when 3 =>
                  if Random_Explored_Tile (X, Y) then
                     UR.Order := Go_To;
                     UR.Goto_X := X;
                     UR.Goto_Y := Y;
                     Do_Goto (U);
                     Count (Gotos) := Count (Gotos) + 1;
                  end if;
               when 4 =>
                  if Pct (5) then
                     Disband (U);
                  end if;
               when others =>
                  for Step in 1 .. 3 loop
                     exit when not UR.Alive or else UR.Moves <= 0;
                     Try_Move (U, Dir_DX (D), Dir_DY (D));
                  end loop;
            end case;
      end case;
   end Play_Unit;

   procedure Play_City (C : City_Id) is
      CR : City_Rec renames G.Cities (C);
   begin
      declare
         Cur : Unit_Id := G.Map (CR.X, CR.Y).Units;
         Mil : Boolean := False;
      begin
         while Cur /= No_Unit loop
            if Is_Military (Cur) and then not Is_Ship (Cur) then
               Mil := True;
            end if;
            Cur := G.Units (Cur).Next;
         end loop;
         if not Mil then
            for K in reverse Unit_Kind loop
               if Unit_Table (K).Military and then not Unit_Table (K).Ship
                 and then Unit_Table (K).Defense >= 2
                 and then Can_Build_Unit (C, K)
               then
                  Set_Production (C, (Is_Unit => True, Unit => K,
                                      Building => Barracks));
                  exit;
               end if;
            end loop;
            return;
         end if;
      end;
      --  make sure caravans and ships get exercised
      if Pct (4) and then Can_Build_Unit (C, Diplomat) then
         Set_Production (C, (Is_Unit => True, Unit => Diplomat,
                             Building => Barracks));
         return;
      end if;
      if Pct (6) and then Can_Build_Unit (C, Caravan) then
         Set_Production (C, (Is_Unit => True, Unit => Caravan,
                             Building => Barracks));
         return;
      end if;
      if Pct (4) then
         for K in reverse Ship_Kind loop
            if Unit_Table (K).Capacity > 0 and then Can_Build_Unit (C, K) then
               Set_Production (C, (Is_Unit => True, Unit => K,
                                   Building => Barracks));
               return;
            end if;
         end loop;
      end if;
      if Pct (10) or else CR.Needs_Choice then
         --  random valid production
         for Try in 1 .. 20 loop
            declare
               Pr : Production;
            begin
               if Pct (50) then
                  Pr := (Is_Unit => True,
                         Unit => Unit_Kind'Val (Roll (Unit_Kind'Pos
                                                      (Unit_Kind'Last) + 1)),
                         Building => Barracks);
               else
                  Pr := (Is_Unit => False, Unit => Warriors,
                         Building => Building_Kind'Val
                           (Roll (Building_Kind'Pos (Building_Kind'Last) + 1)));
               end if;
               if Valid_Production (C, Pr) then
                  Set_Production (C, Pr);
                  Count (Productions) := Count (Productions) + 1;
                  exit;
               end if;
            end;
         end loop;
      end if;
      if Pct (5) then
         for Try in 1 .. 3 loop
            declare
               Pr : constant Production :=
                 (Is_Unit => False, Unit => Warriors,
                  Building => Building_Kind'Val
                    (Roll (Building_Kind'Pos (Building_Kind'Last) + 1)));
            begin
               if Valid_Production (C, Pr) then
                  Queue_Add (C, Pr);
                  Count (Queued) := Count (Queued) + 1;
               end if;
            end;
         end loop;
      elsif Pct (2) then
         Queue_Clear (C);
      end if;
      if CR.Celebrating then
         Count (Celebrations) := Count (Celebrations) + 1;
      end if;
      if Pct (8) and then Buy (C) then
         Count (Buys) := Count (Buys) + 1;
      end if;
      if Pct (10) then
         Toggle_Tile (C, Roll (Num_Radius) + 1);
         Count (Tiles) := Count (Tiles) + 1;
      end if;
      if Pct (3) then
         CR.Focus := Focus_Kind'Val (Roll (4));
         Assign_Workers (C);
      end if;
   end Play_City;

   procedure Play_Diplomacy is
      Q : constant Player_Index := Roll (G.Num_Players - 1) + 2;
      PR : Player_Rec renames G.Players (Human);
   begin
      if not G.Players (Q).Alive or else PR.Relations (Q) = No_Contact then
         return;
      end if;
      case Roll (6) is
         when 0 =>
            if PR.Relations (Q) /= War and then Pct (5) then
               Declare_War (Human, Q);
               Count (Wars) := Count (Wars) + 1;
            end if;
         when 1 =>
            if PR.Relations (Q) = War and then AI.Accepts_Ceasefire (Q, Human)
            then
               Make_Ceasefire (Human, Q);
               Count (Ceasefires) := Count (Ceasefires) + 1;
            end if;
         when 2 =>
            if PR.Relations (Q) in War | Ceasefire
              and then AI.Accepts_Peace (Q, Human)
            then
               Make_Peace (Human, Q);
               Count (Peaces) := Count (Peaces) + 1;
            end if;
         when 3 =>
            for Give in Real_Tech loop
               if Has_Tech (Human, Give) and then Can_Research (Q, Give) then
                  for Get in Real_Tech loop
                     if Has_Tech (Q, Get) and then Can_Research (Human, Get)
                       and then AI.Accepts_Trade (Q, Human, Give => Get,
                                                  Get => Give)
                     then
                        AI.Transfer_Tech (Q, Human, Get);
                        AI.Transfer_Tech (Human, Q, Give);
                        Count (Trades) := Count (Trades) + 1;
                        return;
                     end if;
                  end loop;
               end if;
            end loop;
         when 4 =>
            if PR.Gold >= 50 and then PR.Relations (Q) /= War then
               AI.Receive_Gift (Q, Human, 25, No_Tech);
               Count (Gifts) := Count (Gifts) + 1;
            end if;
         when others =>
            if PR.Relations (Q) /= War
              and then AI.Pays_Tribute (Q, Human, 50, No_Tech)
            then
               Count (Tributes) := Count (Tributes) + 1;
            end if;
      end case;
   end Play_Diplomacy;

   procedure Play_Human_Turn is
      PR : Player_Rec renames G.Players (Human);
   begin
      if PR.Researching = No_Tech then
         for T in Real_Tech loop
            if Can_Research (Human, T) and then Pct (30) then
               PR.Researching := T;
               exit;
            end if;
         end loop;
      end if;
      if Pct (5) then
         PR.Tax := Roll (7);
         PR.Lux := Roll (4);
         if PR.Tax + PR.Lux > 10 then
            PR.Lux := 10 - PR.Tax;
         end if;
         Clamp_Rates (Human);
      end if;
      if Pct (3) then
         for Gv in Government_Kind loop
            if Can_Use_Gov (Human, Gv) and then Gv /= PR.Gov and then Pct (50)
            then
               Start_Revolution (Human, Gv);
               Count (Revolutions) := Count (Revolutions) + 1;
               exit;
            end if;
         end loop;
      end if;
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner = Human then
            Play_City (C);
         end if;
      end loop;
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Owner = Human then
            Play_Unit (U);
         end if;
      end loop;
      if Pct (25) then
         Play_Diplomacy;
      end if;
   end Play_Human_Turn;

   ------------------------------------------------------------------
   --  Save / load round trip
   ------------------------------------------------------------------
   function Same_Files (A, B : String) return Boolean is
      use Ada.Streams;
      use type Ada.Directories.File_Size;
      package SIO renames Ada.Streams.Stream_IO;
      FA, FB : SIO.File_Type;
      BA, BB : Stream_Element_Array (1 .. 4096);
      LA, LB : Stream_Element_Offset;
      Same   : Boolean := True;
   begin
      if Ada.Directories.Size (A) /= Ada.Directories.Size (B) then
         return False;
      end if;
      SIO.Open (FA, SIO.In_File, A);
      SIO.Open (FB, SIO.In_File, B);
      while not SIO.End_Of_File (FA) loop
         SIO.Read (FA, BA, LA);
         SIO.Read (FB, BB, LB);
         if LA /= LB or else BA (1 .. LA) /= BB (1 .. LB) then
            Same := False;
            exit;
         end if;
      end loop;
      SIO.Close (FA);
      SIO.Close (FB);
      return Same;
   end Same_Files;

   procedure Round_Trip is
      function Tag return String is
         T : Unbounded_String;
      begin
         for I in 1 .. Ada.Command_Line.Argument_Count loop
            Append (T, "_" & Ada.Command_Line.Argument (I));
         end loop;
         return To_String (T);
      end Tag;
      --  unique per argument list so parallel runs do not collide
      A : constant String := Test_Paths.Temp_File ("human_a" & Tag & ".sav");
      B : constant String := Test_Paths.Temp_File ("human_b" & Tag & ".sav");
   begin
      if not Game_Flow.Save_Game (A) then
         Fail ("save failed");
      elsif not Game_Flow.Load_Game (A) then
         Fail ("load failed");
      elsif not Game_Flow.Save_Game (B) then
         Fail ("second save failed");
      elsif not Same_Files (A, B) then
         Fail ("save/load round trip differs");
      else
         Count (Saves) := Count (Saves) + 1;
      end if;
   end Round_Trip;

   Opt  : Setup.Game_Options;
   Rich : Boolean := False;
begin
   if Ada.Command_Line.Argument_Count >= 1 then
      Turns := Natural'Value (Ada.Command_Line.Argument (1));
   end if;
   if Ada.Command_Line.Argument_Count >= 2 then
      Seed := Integer'Value (Ada.Command_Line.Argument (2));
   end if;
   if Ada.Command_Line.Argument_Count >= 3 then
      Opt.Style := Setup.Map_Style'Value (Ada.Command_Line.Argument (3));
   end if;
   if Ada.Command_Line.Argument_Count >= 4 then
      Opt.Size := Setup.Map_Size'Value (Ada.Command_Line.Argument (4));
   end if;
   R.Reset (Gen, Seed);
   Opt.Seed := Seed;
   Opt.Num_AI := 4;
   Setup.New_Game (Opt);
   Logic.Ask_Human := Ask_CB'Unrestricted_Access;
   Logic.Notify_Human := Notify_CB'Unrestricted_Access;
   Logic.Caravan_Choice := Caravan_CB'Unrestricted_Access;
   Logic.Diplomat_Choice := Diplomat_CB'Unrestricted_Access;
   Game_Flow.Autosave_Enabled := False;
   Rich := Ada.Command_Line.Argument_Count >= 5
     and then Ada.Command_Line.Argument (5) = "rich";
   if Rich then
      --  start with most of the tech tree to exercise late-game features
      for T in Real_Tech loop
         if T /= Space_Flight then
            G.Players (Human).Techs (T) := True;
         end if;
      end loop;
      G.Players (Human).Gold := 500;
   end if;

   for T in 1 .. Turns loop
      exit when G.Game_Over;
      if Rich then
         --  modern-age shortcuts: nukes available, and some smog to clean
         if G.Wonders (Manhattan_Project) = No_City
           and then Capital (Human) /= No_City
         then
            G.Wonders (Manhattan_Project) := Capital (Human);
            G.Cities (Capital (Human)).Buildings (Manhattan_Project) := True;
         end if;
         for C in City_Index loop
            if G.Cities (C).Alive and then Pct (4) then
               declare
                  I : constant Positive := Roll (Num_Radius - 1) + 2;
                  X : constant Integer := City_Tile_X (C, I);
                  Y : constant Integer := City_Tile_Y (C, I);
               begin
                  if On_Map (Y) and then Is_Land (X, Y)
                    and then G.Map (X, Y).City = No_City
                  then
                     G.Map (X, Y).Pollution := True;
                  end if;
               end;
            end if;
         end loop;
      end if;
      Play_Human_Turn;
      --  the advisors must cope with any game state
      if Advisors.Council (Human).Is_Empty then
         Put_Line ("advisors gave no advice at all");
      end if;
      declare
         Top : constant String := Advisors.Most_Urgent (Human);
         pragma Unreferenced (Top);
      begin
         null;
      end;
      Check_Invariants;
      Game_Flow.End_Human_Turn;
      Check_Invariants;
      if G.Turn mod 40 = 0 then
         Round_Trip;
      end if;
      exit when Failed > 20;
   end loop;

   Put ("seed" & Seed'Image & " ended turn" & G.Turn'Image & " ("
        & Year_String (G.Turn) & ") status "
        & Game_Flow.Outcome'Image (Game_Flow.Status)
        & " human cities" & City_Count (Human)'Image & " | ");
   for A in Action loop
      if Count (A) > 0 then
         Put (Action'Image (A) & Count (A)'Image & " ");
      end if;
   end loop;
   New_Line;
   if Failed > 0 then
      Put_Line ("FAILED invariants:" & Failed'Image);
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   else
      Put_Line ("all invariants held");
   end if;
end Human_Main;
