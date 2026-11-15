-- ***************************************************************************
--                            Ada Empires - World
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
with Rules; use Rules;

package body World is

   ------------------------------------------------------------------
   function Wrap_X (X : Integer) return Integer is
   begin
      return X mod Map_W;
   end Wrap_X;

   function On_Map (Y : Integer) return Boolean is
   begin
      return Y >= 0 and then Y < Map_H;
   end On_Map;

   function Delta_X (X1, X2 : Integer) return Integer is
      D : Integer := Wrap_X (X2) - Wrap_X (X1);
   begin
      if D > Map_W / 2 then
         D := D - Map_W;
      elsif D < -(Map_W / 2) then
         D := D + Map_W;
      end if;
      return D;
   end Delta_X;

   function Dist (X1, Y1, X2, Y2 : Integer) return Natural is
   begin
      return Natural'Max (abs Delta_X (X1, X2), abs (Y2 - Y1));
   end Dist;

   function Dist_Sq (X1, Y1, X2, Y2 : Integer) return Natural is
      DX : constant Integer := Delta_X (X1, X2);
      DY : constant Integer := Y2 - Y1;
   begin
      return DX * DX + DY * DY;
   end Dist_Sq;

   function Is_Land (X, Y : Integer) return Boolean is
   begin
      return On_Map (Y) and then G.Map (Wrap_X (X), Y).Terrain /= Ocean;
   end Is_Land;

   function Is_Coastal (X, Y : Integer) return Boolean is
   begin
      for D in 1 .. 8 loop
         declare
            NX : constant Integer := Wrap_X (X + Dir_DX (D));
            NY : constant Integer := Y + Dir_DY (D);
         begin
            if On_Map (NY) and then G.Map (NX, NY).Terrain = Ocean then
               return True;
            end if;
         end;
      end loop;
      return False;
   end Is_Coastal;

   function Next_To_Land (X, Y : Integer) return Boolean is
   begin
      for D in 1 .. 8 loop
         if Is_Land (X + Dir_DX (D), Y + Dir_DY (D)) then
            return True;
         end if;
      end loop;
      return False;
   end Next_To_Land;

   function Has_Water_Access (X, Y : Integer) return Boolean is
      T : Tile_Rec renames G.Map (Wrap_X (X), Y);
   begin
      if T.River then
         return True;
      end if;
      for D in 1 .. 8 loop
         if Dir_DX (D) = 0 or else Dir_DY (D) = 0 then
            declare
               NX : constant Integer := Wrap_X (X + Dir_DX (D));
               NY : constant Integer := Y + Dir_DY (D);
            begin
               if On_Map (NY) then
                  declare
                     N : Tile_Rec renames G.Map (NX, NY);
                  begin
                     if N.Terrain = Ocean or else N.River
                       or else N.Irrigation or else N.City /= No_City
                     then
                        return True;
                     end if;
                  end;
               end if;
            end;
         end if;
      end loop;
      return False;
   end Has_Water_Access;

   ------------------------------------------------------------------
   function Civ_Name (P : Player_Id) return String is
   begin
      if P = No_Player then
         return "Nobody";
      end if;
      return Img (Civ (G.Players (P).Civ).Name);
   end Civ_Name;

   function Civ_Adj (P : Player_Id) return String is
   begin
      if P = No_Player then
         return "";
      end if;
      return Img (Civ (G.Players (P).Civ).Adj);
   end Civ_Adj;

   function Has_Tech (P : Player_Id; T : Tech_Kind) return Boolean is
   begin
      return T = No_Tech
        or else (P /= No_Player and then G.Players (P).Techs (T));
   end Has_Tech;

   function At_War (P, Q : Player_Id) return Boolean is
   begin
      return P /= No_Player and then Q /= No_Player and then P /= Q
        and then G.Players (P).Relations (Q) = War;
   end At_War;

   function Known_Count (P : Player_Index) return Natural is
      N : Natural := 0;
   begin
      for T in Real_Tech loop
         if G.Players (P).Techs (T) then
            N := N + 1;
         end if;
      end loop;
      return N;
   end Known_Count;

   function Is_Alive (P : Player_Id) return Boolean is
   begin
      return P /= No_Player and then G.Players (P).Alive;
   end Is_Alive;

   ------------------------------------------------------------------
   --  Unit lists
   ------------------------------------------------------------------
   procedure Link (U : Unit_Id) is
      T : Tile_Rec renames G.Map (G.Units (U).X, G.Units (U).Y);
   begin
      G.Units (U).Next := T.Units;
      T.Units := U;
   end Link;

   procedure Unlink (U : Unit_Id) is
      T    : Tile_Rec renames G.Map (G.Units (U).X, G.Units (U).Y);
      Cur  : Unit_Id := T.Units;
      Prev : Unit_Id := No_Unit;
   begin
      while Cur /= No_Unit loop
         if Cur = U then
            if Prev = No_Unit then
               T.Units := G.Units (Cur).Next;
            else
               G.Units (Prev).Next := G.Units (Cur).Next;
            end if;
            G.Units (U).Next := No_Unit;
            return;
         end if;
         Prev := Cur;
         Cur := G.Units (Cur).Next;
      end loop;
   end Unlink;

   function Max_HP (K : Unit_Kind) return Integer is
   begin
      return Unit_Table (K).HP;
   end Max_HP;

   function Create_Unit
     (Owner : Player_Index; Kind : Unit_Kind; X, Y : Integer;
      Home : City_Id := No_City) return Unit_Id is
   begin
      for U in Unit_Index loop
         if not G.Units (U).Alive then
            G.Units (U) := (Alive  => True,
                            Kind   => Kind,
                            Owner  => Owner,
                            X      => Wrap_X (X),
                            Y      => Y,
                            Moves  => 0,
                            HP     => Max_HP (Kind),
                            Home   => Home,
                            others => <>);
            G.Units (U).Moves := Full_Moves (U);
            Link (U);
            Reveal (Owner, X, Y, 1);
            return U;
         end if;
      end loop;
      return No_Unit;
   end Create_Unit;

   procedure Kill_Unit (U : Unit_Id) is
      X : constant Integer := G.Units (U).X;
      Y : constant Integer := G.Units (U).Y;
      Cargo : array (1 .. 16) of Unit_Id := (others => No_Unit);
      N     : Natural := 0;
      Cur   : Unit_Id;
   begin
      if U = No_Unit or else not G.Units (U).Alive then
         return;
      end if;
      Unlink (U);
      G.Units (U).Alive := False;
      --  cargo of a ship
      Cur := G.Map (X, Y).Units;
      while Cur /= No_Unit loop
         if G.Units (Cur).Carried_By = U and then N < Cargo'Last then
            N := N + 1;
            Cargo (N) := Cur;
         end if;
         Cur := G.Units (Cur).Next;
      end loop;
      for I in 1 .. N loop
         if G.Map (X, Y).Terrain = Ocean then
            Kill_Unit (Cargo (I));
         else
            G.Units (Cargo (I)).Carried_By := No_Unit;
         end if;
      end loop;
   end Kill_Unit;

   procedure Place (U : Unit_Id; X, Y : Integer) is
      OX : constant Integer := G.Units (U).X;
      OY : constant Integer := G.Units (U).Y;
      Cargo : array (1 .. 16) of Unit_Id := (others => No_Unit);
      N     : Natural := 0;
      Cur   : Unit_Id;
   begin
      Cur := G.Map (OX, OY).Units;
      while Cur /= No_Unit loop
         if G.Units (Cur).Carried_By = U and then N < Cargo'Last then
            N := N + 1;
            Cargo (N) := Cur;
         end if;
         Cur := G.Units (Cur).Next;
      end loop;
      Unlink (U);
      G.Units (U).X := Wrap_X (X);
      G.Units (U).Y := Y;
      Link (U);
      for I in 1 .. N loop
         Unlink (Cargo (I));
         G.Units (Cargo (I)).X := Wrap_X (X);
         G.Units (Cargo (I)).Y := Y;
         Link (Cargo (I));
      end loop;
   end Place;

   function Full_Moves (U : Unit_Id) return Integer is
      K : constant Unit_Kind := G.Units (U).Kind;
      M : Integer := Unit_Table (K).Moves * 3;
   begin
      if Unit_Table (K).Ship and then Owns_Wonder (G.Units (U).Owner, Magellan)
      then
         M := M + 3;
      end if;
      return M;
   end Full_Moves;

   function Is_Ship (U : Unit_Id) return Boolean is
   begin
      return Unit_Table (G.Units (U).Kind).Ship;
   end Is_Ship;

   function Is_Air (U : Unit_Id) return Boolean is
   begin
      return Unit_Table (G.Units (U).Kind).Air;
   end Is_Air;

   function Carries (K, C : Unit_Kind) return Boolean is
   begin
      if not Unit_Table (K).Ship or else Unit_Table (K).Capacity = 0 then
         return False;
      elsif K = Carrier then
         return Unit_Table (C).Air;
      else
         return not Unit_Table (C).Ship and then not Unit_Table (C).Air;
      end if;
   end Carries;

   function Is_Land_Transport (K : Unit_Kind) return Boolean is
   begin
      return Carries (K, Settlers);
   end Is_Land_Transport;

   function At_Base (U : Unit_Id) return Boolean is
      UR : Unit_Rec renames G.Units (U);
      C  : constant City_Id := G.Map (UR.X, UR.Y).City;
   begin
      return (C /= No_City and then G.Cities (C).Owner = UR.Owner)
        or else (UR.Carried_By /= No_Unit
                 and then G.Units (UR.Carried_By).Kind = Carrier);
   end At_Base;

   function Is_Military (U : Unit_Id) return Boolean is
   begin
      return Unit_Table (G.Units (U).Kind).Military;
   end Is_Military;

   function Tile_Owner (X, Y : Integer) return Player_Id is
      T : Tile_Rec renames G.Map (Wrap_X (X), Y);
   begin
      if T.Units /= No_Unit then
         return G.Units (T.Units).Owner;
      elsif T.City /= No_City then
         return G.Cities (T.City).Owner;
      else
         return No_Player;
      end if;
   end Tile_Owner;

   function Units_On (X, Y : Integer) return Natural is
      N   : Natural := 0;
      Cur : Unit_Id := G.Map (Wrap_X (X), Y).Units;
   begin
      while Cur /= No_Unit loop
         N := N + 1;
         Cur := G.Units (Cur).Next;
      end loop;
      return N;
   end Units_On;

   function Cargo_Count (Ship : Unit_Id) return Natural is
      N   : Natural := 0;
      Cur : Unit_Id := G.Map (G.Units (Ship).X, G.Units (Ship).Y).Units;
   begin
      while Cur /= No_Unit loop
         if G.Units (Cur).Carried_By = Ship then
            N := N + 1;
         end if;
         Cur := G.Units (Cur).Next;
      end loop;
      return N;
   end Cargo_Count;

   function Free_Ship_At (P : Player_Index; X, Y : Integer;
                          For_Air : Boolean := False) return Unit_Id is
      Cur : Unit_Id := G.Map (Wrap_X (X), Y).Units;
   begin
      while Cur /= No_Unit loop
         if G.Units (Cur).Owner = P and then Is_Ship (Cur)
           and then Carries (G.Units (Cur).Kind,
                             (if For_Air then Fighter else Settlers))
           and then Cargo_Count (Cur) < Unit_Table (G.Units (Cur).Kind).Capacity
         then
            return Cur;
         end if;
         Cur := G.Units (Cur).Next;
      end loop;
      return No_Unit;
   end Free_Ship_At;

   function Unit_Name (U : Unit_Id) return String is
   begin
      return Img (Unit_Table (G.Units (U).Kind).Name);
   end Unit_Name;

   function Move_Cost (U : Unit_Id; FX, FY, TX, TY : Integer) return Integer
   is
      K    : constant Unit_Kind := G.Units (U).Kind;
      From : Tile_Rec renames G.Map (Wrap_X (FX), FY);
      To   : Tile_Rec renames G.Map (Wrap_X (TX), TY);
   begin
      if Unit_Table (K).Ship or else Unit_Table (K).Air then
         return 3;
      end if;
      if From.Railroad and then To.Railroad then
         return 0;
      end if;
      if (From.Road or else From.City /= No_City)
        and then (To.Road or else To.City /= No_City)
        and then From.Terrain /= Ocean
      then
         return 1;
      end if;
      if K = Explorer then
         return 1;
      end if;
      if To.Terrain = Ocean then
         return 3;
      end if;
      return Terrain_Table (To.Terrain).Move_Cost * 3;
   end Move_Cost;

   function Terrain_Ok (U : Unit_Id; X, Y : Integer) return Boolean is
      T : Tile_Rec renames G.Map (Wrap_X (X), Y);
   begin
      if Is_Air (U) then
         return True;
      elsif Is_Ship (U) then
         if T.Terrain = Ocean then
            if G.Units (U).Kind = Trireme then
               --  triremes stay within two tiles of land
               for DY in -2 .. 2 loop
                  for DX in -2 .. 2 loop
                     if Is_Land (X + DX, Y + DY) then
                        return True;
                     end if;
                  end loop;
               end loop;
               return False;
            end if;
            return True;
         end if;
         return T.City /= No_City
           and then G.Cities (T.City).Owner = G.Units (U).Owner;
      else
         return T.Terrain /= Ocean;
      end if;
   end Terrain_Ok;

   function Unit_Count (P : Player_Index) return Natural is
      N : Natural := 0;
   begin
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Owner = P then
            N := N + 1;
         end if;
      end loop;
      return N;
   end Unit_Count;

   function Supported_Count (C : City_Id) return Natural is
      N : Natural := 0;
   begin
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Home = C then
            N := N + 1;
         end if;
      end loop;
      return N;
   end Supported_Count;

   ------------------------------------------------------------------
   --  Cities
   ------------------------------------------------------------------
   function Create_City (Owner : Player_Index; X, Y : Integer) return City_Id
   is
      P  : Player_Rec renames G.Players (Owner);
      WX : constant Integer := Wrap_X (X);
   begin
      for C in City_Index loop
         if not G.Cities (C).Alive then
            declare
               CR : City_Rec renames G.Cities (C);
               Idx : constant Positive :=
                 (P.Next_Name - 1) mod Names_Per_Civ + 1;
               Base : constant String := Img (Civ (P.Civ).Cities (Idx));
            begin
               CR := (Alive   => True,
                      Owner   => Owner,
                      X       => WX,
                      Y       => Y,
                      Size    => 1,
                      Founded => G.Turn,
                      others  => <>);
               if P.Next_Name > Names_Per_Civ then
                  CR.Name := To_Name ("New " & Base);
               else
                  CR.Name := To_Name (Base);
               end if;
               P.Next_Name := P.Next_Name + 1;
               if Capital (Owner) = No_City then
                  CR.Buildings (Palace) := True;
               end if;
               G.Map (WX, Y).City := C;
               G.Map (WX, Y).Road := True;
               G.Map (WX, Y).Railroad := Has_Tech (Owner, Railroad);
               G.Map (WX, Y).Hut := False;
               --  a neighbour working this tile loses it to the new city
               declare
                  Old : constant City_Id := G.Map (WX, Y).Worked_By;
               begin
                  if Old /= No_City and then Old /= C then
                     for I in 2 .. Num_Radius loop
                        if G.Cities (Old).Worked (I)
                          and then City_Tile_X (Old, I) = WX
                          and then City_Tile_Y (Old, I) = Y
                        then
                           G.Cities (Old).Worked (I) := False;
                           G.Cities (Old).Entertainers :=
                             G.Cities (Old).Entertainers + 1;
                        end if;
                     end loop;
                  end if;
               end;
               G.Map (WX, Y).Worked_By := C;
               Reveal (Owner, WX, Y, 2);
               return C;
            end;
         end if;
      end loop;
      return No_City;
   end Create_City;

   procedure Remove_City (C : City_Id) is
      CR : City_Rec renames G.Cities (C);
   begin
      for X in 0 .. Map_W - 1 loop
         for Y in 0 .. Map_H - 1 loop
            if G.Map (X, Y).Worked_By = C then
               G.Map (X, Y).Worked_By := No_City;
            end if;
         end loop;
      end loop;
      G.Map (CR.X, CR.Y).City := No_City;
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Home = C then
            G.Units (U).Home := No_City;
         end if;
      end loop;
      CR.Alive := False;
   end Remove_City;

   function City_At (X, Y : Integer) return City_Id is
   begin
      if not On_Map (Y) then
         return No_City;
      end if;
      return G.Map (Wrap_X (X), Y).City;
   end City_At;

   function City_Name (C : City_Id) return String is
   begin
      if C = No_City then
         return "none";
      end if;
      return Img (G.Cities (C).Name);
   end City_Name;

   function Capital (P : Player_Id) return City_Id is
   begin
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner = P
           and then G.Cities (C).Buildings (Palace)
         then
            return C;
         end if;
      end loop;
      return No_City;
   end Capital;

   function City_Count (P : Player_Id) return Natural is
      N : Natural := 0;
   begin
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner = P then
            N := N + 1;
         end if;
      end loop;
      return N;
   end City_Count;

   function Owns_Wonder (P : Player_Id; W : Wonder_Kind) return Boolean is
      C : constant City_Id := G.Wonders (W);
   begin
      return C /= No_City and then G.Cities (C).Alive
        and then G.Cities (C).Owner = P
        and then G.Cities (C).Buildings (W);
   end Owns_Wonder;

   function Wonder_Available (W : Wonder_Kind) return Boolean is
   begin
      return G.Wonders (W) = No_City;
   end Wonder_Available;

   function Has_Building (C : City_Id; B : Building_Kind) return Boolean is
      CR : City_Rec renames G.Cities (C);
   begin
      if CR.Buildings (B) then
         return True;
      end if;
      case B is
         when City_Walls => return Owns_Wonder (CR.Owner, Great_Wall);
         when Cathedral  => return Owns_Wonder (CR.Owner, Michelangelo);
         when others     => return False;
      end case;
   end Has_Building;

   function Nearest_City (P : Player_Id; X, Y : Integer) return City_Id is
      Best   : City_Id := No_City;
      Best_D : Natural := Natural'Last;
   begin
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner = P then
            declare
               D : constant Natural :=
                 Dist (X, Y, G.Cities (C).X, G.Cities (C).Y);
            begin
               if D < Best_D then
                  Best_D := D;
                  Best := C;
               end if;
            end;
         end if;
      end loop;
      return Best;
   end Nearest_City;

   function City_Tile_X (C : City_Id; I : Positive) return Integer is
   begin
      return Wrap_X (G.Cities (C).X + City_Offsets (I).DX);
   end City_Tile_X;

   function City_Tile_Y (C : City_Id; I : Positive) return Integer is
   begin
      return G.Cities (C).Y + City_Offsets (I).DY;
   end City_Tile_Y;

   function Total_Citizens (P : Player_Id) return Natural is
      N : Natural := 0;
   begin
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner = P then
            N := N + G.Cities (C).Size;
         end if;
      end loop;
      return N;
   end Total_Citizens;

   ------------------------------------------------------------------
   --  Visibility
   ------------------------------------------------------------------
   procedure Reveal (P : Player_Index; X, Y, R : Integer) is
   begin
      for DY in -R .. R loop
         if On_Map (Y + DY) then
            for DX in -R .. R loop
               G.Players (P).Visible (Wrap_X (X + DX), Y + DY) := True;
               G.Players (P).Explored (Wrap_X (X + DX), Y + DY) := True;
            end loop;
         end if;
      end loop;
   end Reveal;

   procedure Make_Contact (P, Q : Player_Index) is
   begin
      if P /= Q and then G.Players (P).Relations (Q) = No_Contact
        and then G.Players (P).Alive and then G.Players (Q).Alive
      then
         G.Players (P).Relations (Q) := Peace;
         G.Players (Q).Relations (P) := Peace;
         G.Players (P).Relation_Age (Q) := 0;
         G.Players (Q).Relation_Age (P) := 0;
         if P = Human then
            Message (Human, "You have made contact with the "
                     & Civ_Name (Q) & ".");
         elsif Q = Human then
            Message (Human, "You have made contact with the "
                     & Civ_Name (P) & ".");
         end if;
      end if;
   end Make_Contact;

   procedure Update_Visibility (P : Player_Index) is
      PR : Player_Rec renames G.Players (P);
   begin
      PR.Visible := (others => (others => False));
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Owner = P then
            Reveal (P, G.Units (U).X, G.Units (U).Y,
                    (if Is_Ship (U) or else Is_Air (U)
                       or else G.Units (U).Kind = Explorer
                     then 2 else 1));
         end if;
      end loop;
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner = P then
            Reveal (P, G.Cities (C).X, G.Cities (C).Y, 2);
         end if;
      end loop;
      --  contact detection
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Owner /= P
           and then PR.Visible (G.Units (U).X, G.Units (U).Y)
         then
            Make_Contact (P, G.Units (U).Owner);
         end if;
      end loop;
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner /= P
           and then PR.Visible (G.Cities (C).X, G.Cities (C).Y)
         then
            Make_Contact (P, G.Cities (C).Owner);
         end if;
      end loop;
   end Update_Visibility;

   function Visible (P : Player_Index; X, Y : Integer) return Boolean is
   begin
      return On_Map (Y) and then G.Players (P).Visible (Wrap_X (X), Y);
   end Visible;

   function Explored (P : Player_Index; X, Y : Integer) return Boolean is
   begin
      return On_Map (Y) and then G.Players (P).Explored (Wrap_X (X), Y);
   end Explored;

   ------------------------------------------------------------------
   --  Messages
   ------------------------------------------------------------------
   Max_Msgs : constant := 300;
   Msgs     : array (1 .. Max_Msgs) of Unbounded_String;
   Msg_Head : Natural := 0;   --  index of newest
   Msg_Num  : Natural := 0;

   procedure Message (P : Player_Id; Text : String) is
   begin
      if P /= Human then
         return;
      end if;
      Msg_Head := Msg_Head mod Max_Msgs + 1;
      Msgs (Msg_Head) := To_Unbounded_String
        (Year_String (G.Turn) & ": " & Text);
      if Msg_Num < Max_Msgs then
         Msg_Num := Msg_Num + 1;
      end if;
   end Message;

   function Message_Count return Natural is
   begin
      return Msg_Num;
   end Message_Count;

   function Get_Message (I : Positive) return String is
      Idx : Integer;
   begin
      if I > Msg_Num then
         return "";
      end if;
      Idx := (Msg_Head - I) mod Max_Msgs + 1;
      return To_String (Msgs (Idx));
   end Get_Message;

   procedure Clear_Messages is
   begin
      Msg_Head := 0;
      Msg_Num := 0;
   end Clear_Messages;

   ------------------------------------------------------------------
   function Year_Of (Turn : Natural) return Integer is
      T : constant Integer := Turn;
   begin
      if T < 60 then
         return -4000 + 50 * T;
      elsif T < 100 then
         return -1000 + 25 * (T - 60);
      elsif T < 150 then
         return 1 + 20 * (T - 100);
      elsif T < 200 then
         return 1000 + 10 * (T - 150);
      elsif T < 250 then
         return 1500 + 5 * (T - 200);
      elsif T < 325 then
         return 1750 + 2 * (T - 250);
      else
         return 1900 + (T - 325);
      end if;
   end Year_Of;

   function Year_String (Turn : Natural) return String is
      Y : constant Integer := Year_Of (Turn);
   begin
      if Y < 0 then
         return Img (-Y) & " BC";
      else
         return Img (Y) & " AD";
      end if;
   end Year_String;

end World;
