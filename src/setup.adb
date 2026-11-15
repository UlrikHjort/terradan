-- ***************************************************************************
--                            Ada Empires - Setup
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

with Ada.Calendar;
with World; use World;
with Rules; use Rules;
with Logic;
with Rng;

package body Setup is

   type Grid is array (0 .. Max_W - 1, 0 .. Max_H - 1) of Float;
   type Mask is array (0 .. Max_W - 1, 0 .. Max_H - 1) of Boolean;
   Cont_Sizes : array (0 .. Max_W * Max_H) of Natural := (others => 0);

   --  Value noise wrapping in X.  Cell must divide Map_W.
   procedure Add_Noise (N : in out Grid; Cell : Positive; Weight : Float) is
      GW : constant Positive := Map_W / Cell;
      GH : constant Positive := Map_H / Cell + 2;
      Coarse : array (0 .. GW - 1, 0 .. GH) of Float;

      function Smooth (T : Float) return Float is
      begin
         return T * T * (3.0 - 2.0 * T);
      end Smooth;
   begin
      for I in Coarse'Range (1) loop
         for J in Coarse'Range (2) loop
            Coarse (I, J) := Rng.Uniform;
         end loop;
      end loop;
      for X in 0 .. Map_W - 1 loop
         for Y in 0 .. Map_H - 1 loop
            declare
               IX0 : constant Integer := X / Cell;
               IX1 : constant Integer := (IX0 + 1) mod GW;
               IY0 : constant Integer := Y / Cell;
               IY1 : constant Integer := IY0 + 1;
               FX  : constant Float :=
                 Smooth (Float (X mod Cell) / Float (Cell));
               FY  : constant Float :=
                 Smooth (Float (Y mod Cell) / Float (Cell));
               A   : constant Float :=
                 Coarse (IX0, IY0) * (1.0 - FX) + Coarse (IX1, IY0) * FX;
               B   : constant Float :=
                 Coarse (IX0, IY1) * (1.0 - FX) + Coarse (IX1, IY1) * FX;
            begin
               N (X, Y) := N (X, Y) + Weight * (A * (1.0 - FY) + B * FY);
            end;
         end loop;
      end loop;
   end Add_Noise;

   --  Value V such that Fraction of the masked cells lie above it.
   function Threshold (N : Grid; M : Mask; Fraction : Float) return Float is
      Bins  : constant := 1000;
      Hist  : array (0 .. Bins) of Natural := (others => 0);
      Lo    : Float := Float'Last;
      Hi    : Float := Float'First;
      Total : Natural := 0;
      Acc   : Natural := 0;
      Want  : Natural;
   begin
      for X in 0 .. Map_W - 1 loop
         for Y in 0 .. Map_H - 1 loop
            if M (X, Y) then
               Lo := Float'Min (Lo, N (X, Y));
               Hi := Float'Max (Hi, N (X, Y));
               Total := Total + 1;
            end if;
         end loop;
      end loop;
      if Total = 0 or else Hi <= Lo then
         return Hi;
      end if;
      for X in 0 .. Map_W - 1 loop
         for Y in 0 .. Map_H - 1 loop
            if M (X, Y) then
               Hist (Integer (Float (Bins) * (N (X, Y) - Lo) / (Hi - Lo))) :=
                 Hist (Integer (Float (Bins) * (N (X, Y) - Lo) / (Hi - Lo)))
                 + 1;
            end if;
         end loop;
      end loop;
      Want := Natural (Float (Total) * Fraction);
      for B in reverse Hist'Range loop
         Acc := Acc + Hist (B);
         if Acc >= Want then
            return Lo + (Hi - Lo) * Float (B) / Float (Bins);
         end if;
      end loop;
      return Lo;
   end Threshold;

   procedure Label_Continents is
      Next  : Natural := 0;
      procedure Count_Sizes is
      begin
         Cont_Sizes := (others => 0);
         for X in 0 .. Map_W - 1 loop
            for Y in 0 .. Map_H - 1 loop
               Cont_Sizes (G.Map (X, Y).Continent) :=
                 Cont_Sizes (G.Map (X, Y).Continent) + 1;
            end loop;
         end loop;
      end Count_Sizes;
      Stack : array (1 .. Max_W * Max_H) of Natural;
      SP    : Natural;
   begin
      for X in 0 .. Map_W - 1 loop
         for Y in 0 .. Map_H - 1 loop
            G.Map (X, Y).Continent := 0;
         end loop;
      end loop;
      for X in 0 .. Map_W - 1 loop
         for Y in 0 .. Map_H - 1 loop
            if G.Map (X, Y).Terrain /= Ocean
              and then G.Map (X, Y).Continent = 0
            then
               Next := Next + 1;
               G.Map (X, Y).Continent := Next;
               SP := 1;
               Stack (1) := Y * Map_W + X;
               while SP > 0 loop
                  declare
                     CX : constant Integer := Stack (SP) mod Map_W;
                     CY : constant Integer := Stack (SP) / Map_W;
                  begin
                     SP := SP - 1;
                     for D in 1 .. 8 loop
                        declare
                           NX : constant Integer := Wrap_X (CX + Dir_DX (D));
                           NY : constant Integer := CY + Dir_DY (D);
                        begin
                           if On_Map (NY)
                             and then G.Map (NX, NY).Terrain /= Ocean
                             and then G.Map (NX, NY).Continent = 0
                           then
                              G.Map (NX, NY).Continent := Next;
                              SP := SP + 1;
                              Stack (SP) := NY * Map_W + NX;
                           end if;
                        end;
                     end loop;
                  end;
               end loop;
            end if;
         end loop;
      end loop;
      Count_Sizes;
   end Label_Continents;

   function Continent_Size (Id : Natural) return Natural is
   begin
      return Cont_Sizes (Id);
   end Continent_Size;

   procedure Generate_Map (Opt : Game_Options) is
      Elev  : Grid := (others => (others => 0.0));
      Rough : Grid := (others => (others => 0.0));
      Humid : Grid := (others => (others => 0.0));
      Vari  : Grid := (others => (others => 0.0));
      Temp  : Grid := (others => (others => 0.0));
      All_M : constant Mask := (others => (others => True));
      Land  : Mask := (others => (others => False));
      T_Land, T_Hill, T_Mount, T_Dry, T_Wet, T_Swamp : Float;
      Land_Count : Natural := 0;
   begin
      G.Map := (others => (others => <>));
      case Opt.Style is
         when Continents =>
            Add_Noise (Elev, 20, 0.45);
            Add_Noise (Elev, 10, 0.35);
            Add_Noise (Elev, 5, 0.20);
         when Islands =>
            Add_Noise (Elev, 10, 0.25);
            Add_Noise (Elev, 5, 0.45);
            Add_Noise (Elev, 4, 0.30);
         when Pangaea =>
            Add_Noise (Elev, 20, 0.30);
            Add_Noise (Elev, 10, 0.30);
            Add_Noise (Elev, 5, 0.20);
            --  one big landmass around the middle of the map
            for X in 0 .. Map_W - 1 loop
               for Y in 0 .. Map_H - 1 loop
                  declare
                     DX : constant Float :=
                       abs (Float (X) - Float (Map_W) / 2.0)
                       / (Float (Map_W) / 2.0);
                     DY : constant Float :=
                       abs (Float (Y) - Float (Map_H) / 2.0)
                       / (Float (Map_H) / 2.0);
                  begin
                     Elev (X, Y) := Elev (X, Y)
                       + 0.55 * (1.0 - Float'Min (1.0, DX * DX + DY * DY));
                  end;
               end loop;
            end loop;
      end case;
      for X in 0 .. Map_W - 1 loop
         for Y in 0 .. Map_H - 1 loop
            if Y < 2 or else Y > Map_H - 3 then
               Elev (X, Y) := Elev (X, Y) - 0.5;
            elsif Y < 4 or else Y > Map_H - 5 then
               Elev (X, Y) := Elev (X, Y) - 0.15;
            end if;
         end loop;
      end loop;
      T_Land := Threshold
        (Elev, All_M,
         (case Opt.Land is
             when Sparse   => 0.24,
             when Average  => 0.32,
             when Abundant => 0.42));
      for X in 0 .. Map_W - 1 loop
         for Y in 0 .. Map_H - 1 loop
            Land (X, Y) := Elev (X, Y) > T_Land;
            if Land (X, Y) then
               Land_Count := Land_Count + 1;
            end if;
         end loop;
      end loop;

      Add_Noise (Rough, 5, 0.5);
      Add_Noise (Rough, 4, 0.5);
      Add_Noise (Humid, 10, 0.45);
      Add_Noise (Humid, 5, 0.35);
      Add_Noise (Humid, 4, 0.2);
      Add_Noise (Vari, 4, 0.6);
      for X in 0 .. Map_W - 1 loop
         for Y in 0 .. Map_H - 1 loop
            Humid (X, Y) := Humid (X, Y) + Rng.Uniform * 0.12;
            Vari (X, Y) := Vari (X, Y) + Rng.Uniform * 0.5;
            Rough (X, Y) := Rough (X, Y) + Rng.Uniform * 0.08;
         end loop;
      end loop;
      Add_Noise (Temp, 10, 1.0);
      T_Hill := Threshold (Rough, Land, 0.15);
      T_Mount := Threshold (Rough, Land, 0.05);
      T_Dry := Threshold (Humid, Land, 0.90);
      T_Wet := Threshold (Humid, Land, 0.25);
      T_Swamp := Threshold (Humid, Land, 0.06);

      for X in 0 .. Map_W - 1 loop
         for Y in 0 .. Map_H - 1 loop
            if Land (X, Y) then
               declare
                  Lat : constant Float :=
                    abs (Float (Y) - Float (Map_H - 1) / 2.0)
                    / (Float (Map_H) / 2.0);
                  T   : constant Float :=
                    1.0 - Lat * 1.1 + (Temp (X, Y) - 0.5) * 0.25;
                  H   : constant Float := Humid (X, Y);
                  K   : Terrain_Kind;
               begin
                  if T < 0.12 then
                     K := Arctic;
                  elsif T < 0.27 then
                     K := Tundra;
                  elsif H > T_Swamp then
                     K := Swamp;
                  elsif H > T_Wet then
                     if T > 0.72 then
                        K := Jungle;
                     else
                        K := Forest;
                     end if;
                  elsif H < T_Dry and then T > 0.4 then
                     K := Desert;
                  elsif Vari (X, Y) > 0.55 then
                     K := Grassland;
                  else
                     K := Plains;
                  end if;
                  if Rough (X, Y) > T_Mount and then K /= Arctic then
                     K := Mountains;
                  elsif Rough (X, Y) > T_Hill and then K /= Arctic
                    and then K /= Swamp
                  then
                     K := Hills;
                  end if;
                  G.Map (X, Y).Terrain := K;
               end;
            end if;
         end loop;
      end loop;

      --  rivers flowing downhill from high ground
      declare
         Rivers : constant Natural := Land_Count / 45;
         Made   : Natural := 0;
         Tries  : Natural := 0;
      begin
         while Made < Rivers and then Tries < 5000 loop
            Tries := Tries + 1;
            declare
               X : Integer := Rng.Range_Int (0, Map_W - 1);
               Y : Integer := Rng.Range_Int (2, Map_H - 3);
               Len : Natural := 0;
            begin
               if G.Map (X, Y).Terrain in Hills | Mountains then
                  Made := Made + 1;
                  loop
                     exit when Len > 25;
                     if G.Map (X, Y).Terrain /= Mountains then
                        G.Map (X, Y).River := True;
                     end if;
                     Len := Len + 1;
                     exit when Is_Coastal (X, Y);
                     declare
                        Best   : Integer := 0;
                        Best_E : Float := Elev (X, Y) + 0.02;
                        DXs : constant array (1 .. 4) of Integer :=
                          (1, -1, 0, 0);
                        DYs : constant array (1 .. 4) of Integer :=
                          (0, 0, 1, -1);
                     begin
                        for D in 1 .. 4 loop
                           declare
                              NX : constant Integer := Wrap_X (X + DXs (D));
                              NY : constant Integer := Y + DYs (D);
                           begin
                              if On_Map (NY)
                                and then not G.Map (NX, NY).River
                                and then Elev (NX, NY) + Rng.Uniform * 0.03
                                  < Best_E
                              then
                                 Best := D;
                                 Best_E := Elev (NX, NY);
                              end if;
                           end;
                        end loop;
                        exit when Best = 0;
                        X := Wrap_X (X + DXs (Best));
                        Y := Y + DYs (Best);
                        exit when G.Map (X, Y).Terrain = Ocean;
                     end;
                  end loop;
               end if;
            end;
         end loop;
      end;

      --  specials
      for X in 0 .. Map_W - 1 loop
         for Y in 0 .. Map_H - 1 loop
            if G.Map (X, Y).Terrain = Ocean then
               if Next_To_Land (X, Y) and then Rng.Chance (12) then
                  G.Map (X, Y).Special := True;
               end if;
            elsif Rng.Chance (8) then
               G.Map (X, Y).Special := True;
            end if;
         end loop;
      end loop;

      Label_Continents;
   end Generate_Map;

   function Site_Score (X, Y : Integer) return Integer is
      S : Integer := 0;
      Y2 : Yield;
   begin
      for I in 1 .. Num_Radius loop
         declare
            TX : constant Integer := Wrap_X (X + City_Offsets (I).DX);
            TY : constant Integer := Y + City_Offsets (I).DY;
         begin
            if On_Map (TY) then
               Y2 := Logic.Tile_Yield (TX, TY, No_Player, No_City);
               S := S + Y2.Food * 3 + Y2.Shields * 2 + Y2.Trade;
            end if;
         end;
      end loop;
      if G.Map (X, Y).River then
         S := S + 4;
      end if;
      return S;
   end Site_Score;

   procedure New_Game
     (Human_Civ  : Positive;
      Num_AI     : Positive;
      Difficulty : Natural;
      Seed       : Integer := 0)
   is
   begin
      New_Game ((Human_Civ  => Human_Civ,
                 Num_AI     => Num_AI,
                 Difficulty => Difficulty,
                 Seed       => Seed,
                 others     => <>));
   end New_Game;

   procedure New_Game (Opt : Game_Options) is
      Human_Civ  : constant Positive := Opt.Human_Civ;
      Difficulty : constant Natural := Opt.Difficulty;
      Seed       : constant Integer := Opt.Seed;
      N_Players : constant Player_Index :=
        Player_Index'Min (Last_Civ_Player, Opt.Num_AI + 1);
      Starts_X, Starts_Y : array (Player_Index) of Integer :=
        (others => -1);
      Used_Civ : array (Civ_Index) of Boolean := (others => False);
      S : Integer := Seed;
      Min_D : Integer;
      Placed : Boolean;
   begin
      if S = 0 then
         S := Integer (Ada.Calendar.Seconds (Ada.Calendar.Clock) * 1000.0)
           mod 1_000_000 + 1;
      end if;
      Rng.Reset (S);
      G.Seed := S;
      case Opt.Size is
         when Small  => Map_W := 60;  Map_H := 40;
         when Normal => Map_W := 80;  Map_H := 50;
         when Large  => Map_W := 100; Map_H := 62;
      end case;
      G.Width := Map_W;
      G.Height := Map_H;
      G.Barbarians := Opt.Barbarians;
      G.Units := (others => <>);
      G.Cities := (others => <>);
      G.Players := (others => <>);
      G.Wonders := (others => No_City);
      G.Turn := 0;
      G.Game_Over := False;
      G.Space_Winner := No_Player;
      G.History := (others => (others => (others => 0)));
      G.Difficulty := Difficulty;
      G.Num_Players := N_Players;
      Clear_Messages;

      --  generate until all players fit
      for Attempt in 1 .. 20 loop
         Generate_Map (Opt);
         Min_D := Map_W / 5;
         Placed := True;
         Starts_X := (others => -1);
         loop
            Placed := True;
            for P in 1 .. N_Players loop
               declare
                  Best_S : Integer := -1;
                  BX, BY : Integer := -1;
               begin
                  for Try in 1 .. 600 loop
                     declare
                        X : constant Integer := Rng.Range_Int (0, Map_W - 1);
                        Y : constant Integer := Rng.Range_Int (4, Map_H - 5);
                        Ok : Boolean := True;
                     begin
                        if G.Map (X, Y).Terrain in Grassland | Plains | Hills
                          and then Continent_Size (G.Map (X, Y).Continent) >= 25
                        then
                           for Q in 1 .. P - 1 loop
                              if Dist (X, Y, Starts_X (Q), Starts_Y (Q)) < Min_D
                              then
                                 Ok := False;
                              end if;
                           end loop;
                           if Ok then
                              declare
                                 Sc : constant Integer := Site_Score (X, Y);
                              begin
                                 if Sc > Best_S then
                                    Best_S := Sc;
                                    BX := X;
                                    BY := Y;
                                 end if;
                              end;
                           end if;
                        end if;
                     end;
                  end loop;
                  if BX < 0 then
                     Placed := False;
                     exit;
                  end if;
                  Starts_X (P) := BX;
                  Starts_Y (P) := BY;
               end;
            end loop;
            exit when Placed or else Min_D <= 6;
            Min_D := Min_D - 2;
         end loop;
         exit when Placed;
      end loop;

      --  huts
      for X in 0 .. Map_W - 1 loop
         for Y in 0 .. Map_H - 1 loop
            if G.Map (X, Y).Terrain /= Ocean and then Rng.Chance (3) then
               declare
                  Near : Boolean := False;
               begin
                  for P in 1 .. N_Players loop
                     if Starts_X (P) >= 0
                       and then Dist (X, Y, Starts_X (P), Starts_Y (P)) < 4
                     then
                        Near := True;
                     end if;
                  end loop;
                  G.Map (X, Y).Hut := not Near;
               end;
            end if;
         end loop;
      end loop;

      --  players
      Used_Civ (Human_Civ) := True;
      for P in 1 .. N_Players loop
         declare
            PR : Player_Rec renames G.Players (P);
            U  : Unit_Id;
            pragma Unreferenced (U);
         begin
            PR.Alive := True;
            PR.Is_Human := P = Human;
            if P = Human then
               PR.Civ := Human_Civ;
            else
               loop
                  PR.Civ := Rng.Range_Int (1, Num_Civs);
                  exit when not Used_Civ (PR.Civ);
               end loop;
               Used_Civ (PR.Civ) := True;
               PR.Aggression := Rng.Range_Int (0, 2) + Difficulty / 2;
            end if;
            PR.Gold := 50;
            PR.Tax := 4;
            PR.Lux := 0;
            PR.Gov := Despotism;
            PR.Target_Gov := Despotism;
            if Starts_X (P) >= 0 then
               U := Create_Unit (P, Settlers, Starts_X (P), Starts_Y (P));
               U := Create_Unit (P, Settlers, Starts_X (P), Starts_Y (P));
               U := Create_Unit (P, Warriors, Starts_X (P), Starts_Y (P));
               U := Create_Unit (P, Explorer, Starts_X (P), Starts_Y (P));
               Reveal (P, Starts_X (P), Starts_Y (P), 2);
            else
               PR.Alive := False;
            end if;
         end;
      end loop;
      --  barbarians: always at war, know the whole map
      declare
         BR : Player_Rec renames G.Players (Barbarian);
      begin
         BR.Alive := G.Barbarians;
         BR.Civ := Barbarian_Civ;
         BR.Gov := Despotism;
         BR.Relations := (others => War);
         BR.Relations (Barbarian) := No_Contact;
         BR.Explored := (others => (others => True));
         for P in 1 .. Last_Civ_Player loop
            G.Players (P).Relations (Barbarian) := War;
         end loop;
      end;
      for P in 1 .. N_Players loop
         if G.Players (P).Alive then
            Update_Visibility (P);
         end if;
      end loop;
      Message (Human, "Your people, the " & Civ_Name (Human)
               & ", set out to build a civilization. Found a city with B.");
   end New_Game;

end Setup;
