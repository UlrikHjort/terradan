-- ***************************************************************************
--                            Ada Empires - Logic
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
with World; use World;
with Paths;
with Rng;
with Sound;

package body Logic is

   procedure Notify (Text : String) is
   begin
      Message (Human, Text);
      if Notify_Human /= null then
         Notify_Human (Text);
      end if;
   end Notify;

   ------------------------------------------------------------------
   --  Tiles
   ------------------------------------------------------------------
   function Tile_Yield
     (X, Y : Integer; P : Player_Id; C : City_Id) return Yield
   is
      WX   : constant Integer := Wrap_X (X);
      T    : Tile_Rec renames G.Map (WX, Y);
      Info : Terrain_Info renames Terrain_Table (T.Terrain);
      R    : Yield := Info.Base;
      Center : constant Boolean :=
        C /= No_City and then G.Cities (C).X = WX and then G.Cities (C).Y = Y;
      --  celebrating cities under despotism/monarchy trade like republics
      Celebrates : constant Boolean :=
        C /= No_City and then G.Cities (C).Celebrating
        and then P /= No_Player
        and then G.Players (P).Gov in Despotism | Monarchy;
   begin
      if T.Special then
         R := R + Info.Bonus;
      end if;
      if T.River then
         R.Trade := R.Trade + 1;
      end if;
      if T.Road and then Info.Road_Trade then
         R.Trade := R.Trade + 1;
      end if;
      if T.Irrigation or else (Center and then Info.Irr_Bonus > 0) then
         R.Food := R.Food + Info.Irr_Bonus;
      end if;
      if T.Mine then
         R.Shields := R.Shields + Info.Mine_Bonus;
      end if;
      if T.Railroad and then R.Shields > 0 then
         R.Shields := R.Shields + 1;
      end if;
      if T.Terrain = Ocean and then C /= No_City then
         if Has_Building (C, Harbour) then
            R.Food := R.Food + 1;
         end if;
         if G.Cities (C).Buildings (Colossus) then
            R.Trade := R.Trade + 1;
         end if;
      end if;
      if T.Pollution then
         R := (R.Food - R.Food / 2, R.Shields - R.Shields / 2,
               R.Trade - R.Trade / 2);
      end if;
      if Center and then R.Shields = 0 then
         R.Shields := 1;
      end if;
      if P /= No_Player then
         declare
            Gov : Gov_Info renames Gov_Table (G.Players (P).Gov);
         begin
            if Gov.Tile_Penalty and then not Celebrates then
               if R.Food > 2 then
                  R.Food := R.Food - 1;
               end if;
               if R.Shields > 2 then
                  R.Shields := R.Shields - 1;
               end if;
               if R.Trade > 2 then
                  R.Trade := R.Trade - 1;
               end if;
            end if;
            if (Gov.Trade_Bonus or else Celebrates) and then R.Trade > 0 then
               R.Trade := R.Trade + 1;
            end if;
         end;
      end if;
      return R;
   end Tile_Yield;

   ------------------------------------------------------------------
   --  Cities
   ------------------------------------------------------------------
   function Food_Box (Size : Natural) return Natural is
   begin
      return (Size + 1) * 10;
   end Food_Box;

   function Max_Size (C : City_Id) return Natural is
   begin
      if Has_Building (C, Aqueduct) then
         return 20;
      else
         return 8;
      end if;
   end Max_Size;

   function Content_Base (P : Player_Index) return Integer is
      Base : Integer := 4;
      N    : constant Natural := City_Count (P);
      Lim  : Natural;
   begin
      if G.Players (P).Is_Human then
         Base := 5 - G.Difficulty;
      end if;
      case G.Players (P).Gov is
         when Anarchy | Despotism => Lim := 8;
         when Monarchy            => Lim := 11;
         when Republic            => Lim := 14;
         when Democracy           => Lim := 18;
      end case;
      if N > Lim then
         Base := Base - (1 + (N - Lim - 1) / 6);
      end if;
      return Integer'Max (0, Base);
   end Content_Base;

   function Compute (C : City_Id) return City_Stats is
      CR  : City_Rec renames G.Cities (C);
      P   : constant Player_Index := CR.Owner;
      PR  : Player_Rec renames G.Players (P);
      Gov : Gov_Info renames Gov_Table (PR.Gov);
      S   : City_Stats;
      Y   : Yield;
      Settlers_N : Natural := 0;
      Workers    : Integer;
      Net, Lux   : Integer;
      Cap        : City_Id;
      Martial    : Natural := 0;
      Aggressive : Natural := 0;
      Cur        : Unit_Id;

      procedure Make_Content (N : Integer) is
         M : constant Integer := Integer'Min (N, S.Unhappy);
      begin
         if M > 0 then
            S.Unhappy := S.Unhappy - M;
            S.Content := S.Content + M;
         end if;
      end Make_Content;
   begin
      for I in 1 .. Num_Radius loop
         if CR.Worked (I) and then On_Map (City_Tile_Y (C, I)) then
            Y := Tile_Yield (City_Tile_X (C, I), City_Tile_Y (C, I), P, C);
            S.Food := S.Food + Y.Food;
            S.Shields := S.Shields + Y.Shields;
            S.Trade := S.Trade + Y.Trade;
         end if;
      end loop;
      for R in CR.Routes'Range loop
         if CR.Routes (R) /= No_City and then G.Cities (CR.Routes (R)).Alive
         then
            S.Trade := S.Trade + Route_Trade (C, CR.Routes (R));
         end if;
      end loop;

      --  supported units
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Home = C then
            S.Supported := S.Supported + 1;
            if G.Units (U).Kind = Settlers then
               Settlers_N := Settlers_N + 1;
            end if;
         end if;
      end loop;
      S.Free_Units := Gov.Free_Units;
      S.Shield_Upkeep := Integer'Max (0, S.Supported - S.Free_Units);
      S.Food_Upkeep := 2 * CR.Size + Settlers_N * Gov.Settler_Food;
      S.Food_Surplus := S.Food - S.Food_Upkeep;

      declare
         Base_S : constant Integer := S.Shields;
      begin
         if CR.Buildings (Factory) then
            S.Shields := S.Shields + Base_S / 2;
            if CR.Buildings (Power_Plant) then
               S.Shields := S.Shields + Base_S / 4;
            end if;
         end if;
         if CR.Buildings (Pyramids) then
            S.Shields := S.Shields + Base_S / 4;
         end if;
         if Owns_Wonder (P, Hoover_Dam) then
            S.Shields := S.Shields + Base_S / 4;
         end if;
      end;
      S.Shield_Surplus := S.Shields - S.Shield_Upkeep;

      --  corruption
      Cap := Capital (P);
      if CR.Buildings (Palace) then
         S.Corruption := 0;
      else
         declare
            D : Integer := 20;
         begin
            if Cap /= No_City then
               D := Dist (CR.X, CR.Y, G.Cities (Cap).X, G.Cities (Cap).Y);
            end if;
            S.Corruption := S.Trade * D * Gov.Corruption / 100;
            if Has_Building (C, Courthouse) then
               S.Corruption := S.Corruption / 2;
            end if;
            S.Corruption := Integer'Min (S.Corruption, S.Trade);
         end;
      end if;
      Net := S.Trade - S.Corruption;

      if PR.Gov = Anarchy then
         S.Lux := Net;
         S.Tax := 0;
         S.Sci := 0;
      else
         S.Lux := Net * PR.Lux / 10;
         S.Tax := Net * PR.Tax / 10;
         S.Sci := Net - S.Lux - S.Tax;
      end if;
      S.Lux := S.Lux + 2 * CR.Entertainers;

      if Has_Building (C, Marketplace) then
         S.Tax := S.Tax + S.Tax / 2;
         S.Lux := S.Lux + S.Lux / 2;
      end if;
      if Has_Building (C, Bank) then
         S.Tax := S.Tax + S.Tax / 2;
         S.Lux := S.Lux + S.Lux / 2;
      end if;
      declare
         Base_Sci : constant Integer := S.Sci;
      begin
         if Has_Building (C, Library) then
            S.Sci := S.Sci + Base_Sci / 2;
         end if;
         if Has_Building (C, University_B) then
            S.Sci := S.Sci + Base_Sci / 2;
         end if;
         if CR.Buildings (Copernicus) then
            S.Sci := S.Sci + Base_Sci;
         end if;
         if CR.Buildings (Newton_College) then
            S.Sci := S.Sci + Base_Sci;
         end if;
      end;

      for B in Building_Kind loop
         if CR.Buildings (B) then
            S.Building_Upkeep := S.Building_Upkeep
              + Building_Table (B).Upkeep;
         end if;
      end loop;

      --  happiness
      S.Entertainers := CR.Entertainers;
      Workers := Integer (CR.Size) - Integer (CR.Entertainers);
      S.Unhappy := Integer'Max (0, Workers - Content_Base (P));
      S.Content := Workers - S.Unhappy;
      S.Happy := 0;

      Lux := S.Lux;
      while Lux >= 2 loop
         if S.Content > 0 then
            S.Content := S.Content - 1;
            S.Happy := S.Happy + 1;
         elsif S.Unhappy > 0 then
            S.Unhappy := S.Unhappy - 1;
            S.Content := S.Content + 1;
         else
            exit;
         end if;
         Lux := Lux - 2;
      end loop;

      if Has_Building (C, Temple) then
         Make_Content (2);
      end if;
      if Has_Building (C, Colosseum) then
         Make_Content (3);
      end if;
      if Has_Building (C, Cathedral) then
         Make_Content (3);
      end if;
      if Owns_Wonder (P, Hanging_Gardens) then
         Make_Content (1);
      end if;

      if Gov.Martial_Law then
         Cur := G.Map (CR.X, CR.Y).Units;
         while Cur /= No_Unit loop
            if Is_Military (Cur) and then not Is_Ship (Cur) then
               Martial := Martial + 1;
            end if;
            Cur := G.Units (Cur).Next;
         end loop;
         Make_Content (Natural'Min (Martial, 3));
      end if;

      if Gov.War_Unhappy > 0 then
         for U in Unit_Index loop
            if G.Units (U).Alive and then G.Units (U).Home = C
              and then Is_Military (U)
              and then Unit_Table (G.Units (U).Kind).Attack > 0
              and then City_At (G.Units (U).X, G.Units (U).Y) = No_City
            then
               declare
                  NC : constant City_Id :=
                    Nearest_City (P, G.Units (U).X, G.Units (U).Y);
               begin
                  if NC = No_City
                    or else Dist (G.Units (U).X, G.Units (U).Y,
                                  G.Cities (NC).X, G.Cities (NC).Y) > 3
                  then
                     Aggressive := Aggressive + Gov.War_Unhappy;
                  end if;
               end;
            end if;
         end loop;
         for I in 1 .. Aggressive loop
            if S.Content > 0 then
               S.Content := S.Content - 1;
               S.Unhappy := S.Unhappy + 1;
            elsif S.Happy > 0 then
               S.Happy := S.Happy - 1;
               S.Unhappy := S.Unhappy + 1;
            end if;
         end loop;
      end if;

      S.Disorder := S.Unhappy > S.Happy;
      if S.Disorder then
         S.Tax := 0;
         S.Sci := 0;
         S.Shield_Surplus := Integer'Min (0, S.Shield_Surplus);
      end if;
      return S;
   end Compute;

   function Tile_Available (C : City_Id; I : Positive) return Boolean is
      X : constant Integer := City_Tile_X (C, I);
      Y : constant Integer := City_Tile_Y (C, I);
      P : constant Player_Index := G.Cities (C).Owner;
      Own : Player_Id;
   begin
      if not On_Map (Y) or else G.Map (X, Y).Worked_By /= No_City then
         return False;
      end if;
      Own := Tile_Owner (X, Y);
      if Own /= No_Player and then Own /= P then
         return False;
      end if;
      return Explored (P, X, Y);
   end Tile_Available;

   procedure Toggle_Tile (C : City_Id; I : Positive) is
      CR : City_Rec renames G.Cities (C);

      procedure Work (J : Positive) is
      begin
         CR.Worked (J) := True;
         G.Map (City_Tile_X (C, J), City_Tile_Y (C, J)).Worked_By := C;
      end Work;

      procedure Free (J : Positive) is
      begin
         CR.Worked (J) := False;
         G.Map (City_Tile_X (C, J), City_Tile_Y (C, J)).Worked_By := No_City;
      end Free;

      function Value (J : Positive) return Integer is
         Y : constant Yield :=
           Tile_Yield (City_Tile_X (C, J), City_Tile_Y (C, J), CR.Owner, C);
      begin
         return 3 * Y.Food + 2 * Y.Shields + 2 * Y.Trade;
      end Value;
   begin
      if I = 1 then
         Assign_Workers (C);
         return;
      end if;
      if CR.Worked (I) then
         Free (I);
         CR.Entertainers := CR.Entertainers + 1;
         CR.Manual := True;
      elsif Tile_Available (C, I) then
         if CR.Entertainers > 0 then
            CR.Entertainers := CR.Entertainers - 1;
         else
            --  move the least valuable worker here
            declare
               Worst : Natural := 0;
            begin
               for J in 2 .. Num_Radius loop
                  if CR.Worked (J)
                    and then (Worst = 0 or else Value (J) < Value (Worst))
                  then
                     Worst := J;
                  end if;
               end loop;
               if Worst = 0 then
                  return;
               end if;
               Free (Worst);
            end;
         end if;
         Work (I);
         CR.Manual := True;
      end if;
   end Toggle_Tile;

   --  Keep a hand-made assignment valid (tiles lost to enemies etc.).
   procedure Validate_Manual (C : City_Id) is
      CR : City_Rec renames G.Cities (C);
      Workers : Natural := 0;
   begin
      for I in 2 .. Num_Radius loop
         if CR.Worked (I) then
            declare
               X : constant Integer := City_Tile_X (C, I);
               Y : constant Integer := City_Tile_Y (C, I);
               Own : constant Player_Id :=
                 (if On_Map (Y) then Tile_Owner (X, Y) else No_Player);
            begin
               if not On_Map (Y) or else G.Map (X, Y).Worked_By /= C
                 or else (Own /= No_Player and then Own /= CR.Owner)
               then
                  CR.Worked (I) := False;
                  if On_Map (Y) and then G.Map (X, Y).Worked_By = C then
                     G.Map (X, Y).Worked_By := No_City;
                  end if;
               else
                  Workers := Workers + 1;
               end if;
            end;
         end if;
      end loop;
      if Workers > CR.Size then
         Assign_Workers (C);
      else
         CR.Entertainers := CR.Size - Workers;
      end if;
   end Validate_Manual;

   procedure Assign_Workers (C : City_Id) is
      CR : City_Rec renames G.Cities (C);
      P  : constant Player_Index := CR.Owner;
      Ws, Wt : Integer := 3;
      Scores : array (1 .. Num_Radius) of Integer := (others => 0);
      S : City_Stats;

      function Available (I : Positive) return Boolean is
         X : constant Integer := City_Tile_X (C, I);
         Y : constant Integer := City_Tile_Y (C, I);
         Own : Player_Id;
      begin
         if not On_Map (Y) then
            return False;
         end if;
         if G.Map (X, Y).Worked_By /= No_City then
            return False;
         end if;
         Own := Tile_Owner (X, Y);
         if Own /= No_Player and then Own /= P then
            return False;
         end if;
         return Explored (P, X, Y);
      end Available;

      procedure Release is
      begin
         for I in 2 .. Num_Radius loop
            if CR.Worked (I) then
               declare
                  X : constant Integer := City_Tile_X (C, I);
                  Y : constant Integer := City_Tile_Y (C, I);
               begin
                  if On_Map (Y) and then G.Map (X, Y).Worked_By = C then
                     G.Map (X, Y).Worked_By := No_City;
                  end if;
               end;
            end if;
            CR.Worked (I) := False;
         end loop;
         CR.Worked (1) := True;
         G.Map (CR.X, CR.Y).Worked_By := C;
      end Release;

      Yields : array (1 .. Num_Radius) of Yield;
      Food_Upkeep : Integer := 2 * CR.Size;
      Wf_Hi, Wf_Lo : Integer := 6;
      Want_Surplus : Integer := 2;

      --  Greedy: food is valued highly until the city reaches its desired
      --  food surplus, after which shields and trade dominate.
      procedure Pick is
         Best   : Natural;
         Best_V : Integer;
         V      : Integer;
         Count  : Natural := 0;
         Food   : Integer;
      begin
         Release;
         for I in 2 .. Num_Radius loop
            if Available (I) then
               Yields (I) :=
                 Tile_Yield (City_Tile_X (C, I), City_Tile_Y (C, I), P, C);
               Scores (I) := 1;
            else
               Scores (I) := -1;
            end if;
         end loop;
         Food := Tile_Yield (CR.X, CR.Y, P, C).Food;
         while Count < CR.Size loop
            Best := 0;
            Best_V := Integer'First;
            for I in 2 .. Num_Radius loop
               if Scores (I) > 0 and then not CR.Worked (I) then
                  V := Yields (I).Shields * Ws + Yields (I).Trade * Wt
                    + Yields (I).Food
                      * (if Food < Food_Upkeep + Want_Surplus
                         then Wf_Hi else Wf_Lo);
                  if V > Best_V then
                     Best_V := V;
                     Best := I;
                  end if;
               end if;
            end loop;
            exit when Best = 0;
            CR.Worked (Best) := True;
            Scores (Best) := Best_V + 1;
            Food := Food + Yields (Best).Food;
            G.Map (City_Tile_X (C, Best), City_Tile_Y (C, Best)).Worked_By
              := C;
            Count := Count + 1;
         end loop;
         CR.Entertainers := CR.Size - Count;
      end Pick;

      procedure Set_Weights (F : Focus_Kind) is
      begin
         case F is
            when Balanced     =>
               Wf_Hi := 8; Wf_Lo := 2; Ws := 4; Wt := 3;
               Want_Surplus := 2 + CR.Size / 4;
            when Food_Focus   =>
               Wf_Hi := 10; Wf_Lo := 10; Ws := 2; Wt := 1;
               Want_Surplus := 99;
            when Shield_Focus =>
               Wf_Hi := 8; Wf_Lo := 1; Ws := 8; Wt := 2;
               Want_Surplus := 1;
            when Trade_Focus  =>
               Wf_Hi := 8; Wf_Lo := 1; Ws := 2; Wt := 7;
               Want_Surplus := 1;
         end case;
         if CR.Size >= Max_Size (C) then
            Want_Surplus := 0;
            Wf_Lo := 0;
         end if;
      end Set_Weights;

      Guard : Natural := 0;
   begin
      CR.Manual := False;
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Home = C
           and then G.Units (U).Kind = Settlers
         then
            Food_Upkeep := Food_Upkeep
              + Gov_Table (G.Players (P).Gov).Settler_Food;
         end if;
      end loop;
      Set_Weights (CR.Focus);
      Pick;
      S := Compute (C);
      if S.Food_Surplus < 0 and then CR.Focus /= Food_Focus then
         Set_Weights (Food_Focus);
         Pick;
         S := Compute (C);
      end if;
      --  avoid civil disorder by turning workers into entertainers
      while S.Disorder and then Guard < 25 loop
         Guard := Guard + 1;
         declare
            Worst : Natural := 0;
         begin
            for I in 2 .. Num_Radius loop
               if CR.Worked (I)
                 and then (Worst = 0 or else Scores (I) < Scores (Worst))
               then
                  Worst := I;
               end if;
            end loop;
            exit when Worst = 0;
            CR.Worked (Worst) := False;
            G.Map (City_Tile_X (C, Worst), City_Tile_Y (C, Worst)).Worked_By
              := No_City;
            CR.Entertainers := CR.Entertainers + 1;
         end;
         S := Compute (C);
      end loop;
   end Assign_Workers;

   ------------------------------------------------------------------
   --  Production
   ------------------------------------------------------------------
   function Obsolete (P : Player_Id; K : Unit_Kind) return Boolean is
   begin
      case K is
         when Warriors | Phalanx => return Has_Tech (P, Feudalism);
         when Pikemen | Archers  => return Has_Tech (P, Gunpowder);
         when Musketeers | Legion =>
            return Has_Tech (P, Conscription);
         when Knights            =>
            return Has_Tech (P, Conscription)
              or else Has_Tech (P, Automobile);
         when Horsemen | Chariot => return Has_Tech (P, Chivalry);
         when Riflemen           => return Has_Tech (P, Mass_Production);
         when Catapult           => return Has_Tech (P, Metallurgy);
         when Cannon             => return Has_Tech (P, Machine_Tools);
         when Trireme            => return Has_Tech (P, Navigation);
         when Caravel            => return Has_Tech (P, Magnetism);
         when Diplomat           => return Has_Tech (P, Espionage);
         when Ironclad           => return Has_Tech (P, Electricity);
         when Frigate            => return Has_Tech (P, Industrialization);
         when others             => return False;
      end case;
   end Obsolete;

   function Can_Build_Unit (C : City_Id; K : Unit_Kind) return Boolean is
      CR : City_Rec renames G.Cities (C);
   begin
      if not Has_Tech (CR.Owner, Unit_Table (K).Tech)
        or else Obsolete (CR.Owner, K)
      then
         return False;
      end if;
      if Unit_Table (K).Ship and then not Is_Coastal (CR.X, CR.Y) then
         return False;
      end if;
      if K = Nuclear and then G.Wonders (Manhattan_Project) = No_City then
         return False;
      end if;
      return True;
   end Can_Build_Unit;

   function Can_Build (C : City_Id; B : Building_Kind) return Boolean is
      CR   : City_Rec renames G.Cities (C);
      Info : Building_Info renames Building_Table (B);
   begin
      if CR.Buildings (B) or else not Has_Tech (CR.Owner, Info.Tech) then
         return False;
      end if;
      if Info.Needs /= B and then not CR.Buildings (Info.Needs) then
         return False;
      end if;
      if B in Wonder_Kind and then not Wonder_Available (B) then
         return False;
      end if;
      if (B = Harbour or else B = Colossus or else B = Magellan)
        and then not Is_Coastal (CR.X, CR.Y)
      then
         return False;
      end if;
      if B = City_Walls and then Has_Building (C, City_Walls) then
         return False;
      end if;
      if B = Cathedral and then Has_Building (C, Cathedral) then
         return False;
      end if;
      return True;
   end Can_Build;

   function Valid_Production (C : City_Id; Pr : Production) return Boolean is
   begin
      if Pr.Is_Unit then
         return Can_Build_Unit (C, Pr.Unit);
      else
         return Can_Build (C, Pr.Building);
      end if;
   end Valid_Production;

   function Prod_Cost (C : City_Id; Pr : Production) return Positive is
      Base : Positive;
      P    : constant Player_Index := G.Cities (C).Owner;
   begin
      if Pr.Is_Unit then
         Base := Unit_Table (Pr.Unit).Cost;
      else
         Base := Building_Table (Pr.Building).Cost;
      end if;
      if not G.Players (P).Is_Human then
         case G.Difficulty is
            when 0      => Base := Base * 6 / 5;
            when 2      => Base := Base * 17 / 20;
            when others => null;
         end case;
      end if;
      return Positive'Max (1, Base);
   end Prod_Cost;

   function Prod_Name (Pr : Production) return String is
   begin
      if Pr.Is_Unit then
         return Img (Unit_Table (Pr.Unit).Name);
      else
         return Img (Building_Table (Pr.Building).Name);
      end if;
   end Prod_Name;

   function Buy_Cost (C : City_Id) return Natural is
      CR   : City_Rec renames G.Cities (C);
      Remain  : constant Integer := Prod_Cost (C, CR.Prod) - CR.Shields;
      Cost : Integer;
   begin
      if Remain <= 0 then
         return 0;
      end if;
      Cost := 2 * Remain + Remain * Remain / 20;
      if CR.Shields = 0 then
         Cost := Cost * 2;
      end if;
      if not CR.Prod.Is_Unit and then CR.Prod.Building in Wonder_Kind then
         Cost := Cost * 2;
      end if;
      return Cost;
   end Buy_Cost;

   function Buy (C : City_Id) return Boolean is
      CR   : City_Rec renames G.Cities (C);
      Cost : constant Natural := Buy_Cost (C);
      PR   : Player_Rec renames G.Players (CR.Owner);
   begin
      if Cost = 0 or else Cost > PR.Gold or else CR.Bought then
         return False;
      end if;
      PR.Gold := PR.Gold - Cost;
      CR.Shields := Prod_Cost (C, CR.Prod);
      CR.Bought := True;
      return True;
   end Buy;

   function Turns_To_Complete (C : City_Id) return Integer is
      CR  : City_Rec renames G.Cities (C);
      S   : constant City_Stats := Compute (C);
      Remain : constant Integer := Prod_Cost (C, CR.Prod) - CR.Shields;
   begin
      if Remain <= 0 then
         return 1;
      elsif S.Shield_Surplus <= 0 then
         return -1;
      else
         return (Remain + S.Shield_Surplus - 1) / S.Shield_Surplus;
      end if;
   end Turns_To_Complete;

   function Turns_To_Grow (C : City_Id) return Integer is
      CR  : City_Rec renames G.Cities (C);
      S   : constant City_Stats := Compute (C);
      Remain : constant Integer := Food_Box (CR.Size) - CR.Food;
   begin
      if S.Food_Surplus <= 0 then
         return -1;
      elsif Remain <= 0 then
         return 1;
      else
         return (Remain + S.Food_Surplus - 1) / S.Food_Surplus;
      end if;
   end Turns_To_Grow;

   procedure Set_Production (C : City_Id; Pr : Production) is
   begin
      G.Cities (C).Prod := Pr;
      G.Cities (C).Needs_Choice := False;
   end Set_Production;

   function Best_Defender_Kind (C : City_Id) return Unit_Kind is
      Best : Unit_Kind := Warriors;
   begin
      for K in Unit_Kind loop
         if Unit_Table (K).Military and then not Unit_Table (K).Ship
           and then Can_Build_Unit (C, K)
           and then (Unit_Table (K).Defense > Unit_Table (Best).Defense
                     or else (Unit_Table (K).Defense
                              = Unit_Table (Best).Defense
                              and then Unit_Table (K).HP
                                > Unit_Table (Best).HP))
         then
            Best := K;
         end if;
      end loop;
      return Best;
   end Best_Defender_Kind;

   procedure Queue_Add (C : City_Id; Pr : Production) is
      CR : City_Rec renames G.Cities (C);
   begin
      if CR.Queue_Len < Max_Queue then
         CR.Queue_Len := CR.Queue_Len + 1;
         CR.Queue (CR.Queue_Len) := Pr;
      end if;
   end Queue_Add;

   procedure Queue_Clear (C : City_Id) is
   begin
      G.Cities (C).Queue_Len := 0;
   end Queue_Clear;

   --  Start the next valid item from the queue; False if none.
   function Next_From_Queue (C : City_Id) return Boolean is
      CR : City_Rec renames G.Cities (C);
      Pr : Production;
   begin
      while CR.Queue_Len > 0 loop
         Pr := CR.Queue (1);
         CR.Queue (1 .. CR.Queue_Len - 1) := CR.Queue (2 .. CR.Queue_Len);
         CR.Queue_Len := CR.Queue_Len - 1;
         if Valid_Production (C, Pr) then
            CR.Prod := Pr;
            CR.Needs_Choice := False;
            Message (CR.Owner, City_Name (C) & " starts building "
                     & Prod_Name (Pr) & ".");
            return True;
         end if;
      end loop;
      return False;
   end Next_From_Queue;

   function Would_Celebrate (C : City_Id; S : City_Stats) return Boolean is
   begin
      return G.Cities (C).Size >= 3 and then S.Unhappy = 0
        and then not S.Disorder
        and then S.Happy * 2 >= G.Cities (C).Size;
   end Would_Celebrate;

   procedure Complete_Production (C : City_Id) is
      CR   : City_Rec renames G.Cities (C);
      P    : constant Player_Index := CR.Owner;
      Cost : constant Positive := Prod_Cost (C, CR.Prod);
   begin
      if CR.Shields < Cost then
         return;
      end if;
      if not Valid_Production (C, CR.Prod) then
         Message (P, City_Name (C) & " can no longer build "
                  & Prod_Name (CR.Prod) & ".");
         if not Next_From_Queue (C) then
            CR.Prod := (Is_Unit => True, Unit => Best_Defender_Kind (C),
                        Building => Barracks);
            CR.Needs_Choice := True;
         end if;
         return;
      end if;
      if CR.Prod.Is_Unit then
         if CR.Prod.Unit = Settlers and then CR.Size <= 1 then
            Message (P, City_Name (C)
                     & " must grow to size 2 to build Settlers.");
            CR.Shields := Cost;
            return;
         end if;
         declare
            U : constant Unit_Id :=
              Create_Unit (P, CR.Prod.Unit, CR.X, CR.Y, C);
         begin
            if U /= No_Unit then
               CR.Shields := CR.Shields - Cost;
               if Has_Building (C, Barracks) then
                  G.Units (U).Veteran := True;
               end if;
               if CR.Prod.Unit = Settlers then
                  CR.Size := CR.Size - 1;
                  CR.Food := Integer'Min (CR.Food, Food_Box (CR.Size));
                  Assign_Workers (C);
               end if;
               Message (P, City_Name (C) & " builds " & Unit_Name (U) & ".");
               if CR.Queue_Len > 0 and then Next_From_Queue (C) then
                  null;   --  units repeat only when the queue is empty
               end if;
            end if;
         end;
      else
         declare
            B : constant Building_Kind := CR.Prod.Building;
         begin
            if B = Palace then
               for O in City_Index loop
                  if G.Cities (O).Alive and then G.Cities (O).Owner = P then
                     G.Cities (O).Buildings (Palace) := False;
                  end if;
               end loop;
            end if;
            CR.Buildings (B) := True;
            CR.Shields := CR.Shields - Cost;
            if B = Space_Colony then
               G.Wonders (B) := C;
               G.Space_Winner := P;
               G.Game_Over := True;
               if P = Human then
                  Sound.Play (Sound.Wonder_Fx);
                  Notify ("Your colony ship has been launched from "
                          & City_Name (C) & "! A new world awaits.");
               else
                  Notify ("The " & Civ_Name (P) & " have launched a colony"
                          & " ship from " & City_Name (C) & "!");
               end if;
               CR.Needs_Choice := True;
               return;
            end if;
            if B in Wonder_Kind then
               G.Wonders (B) := C;
               if P = Human then
                  Sound.Play (Sound.Wonder_Fx);
                  Notify ("You have completed " & Img (Building_Table (B).Name)
                          & " in " & City_Name (C) & "!");
               else
                  Message (Human, "The " & Civ_Name (P) & " have completed "
                           & Img (Building_Table (B).Name) & ".");
               end if;
               --  other cities building this wonder must switch
               for O in City_Index loop
                  if O /= C and then G.Cities (O).Alive
                    and then not G.Cities (O).Prod.Is_Unit
                    and then G.Cities (O).Prod.Building = B
                  then
                     G.Cities (O).Prod :=
                       (Is_Unit => True, Unit => Best_Defender_Kind (O),
                        Building => Barracks);
                     G.Cities (O).Needs_Choice := not Next_From_Queue (O);
                     Message (G.Cities (O).Owner, City_Name (O)
                              & " can no longer build "
                              & Img (Building_Table (B).Name) & ".");
                  end if;
               end loop;
            else
               Message (P, City_Name (C) & " completes "
                        & Img (Building_Table (B).Name) & ".");
            end if;
            CR.Prod := (Is_Unit => True, Unit => Best_Defender_Kind (C),
                        Building => Barracks);
            CR.Needs_Choice := not Next_From_Queue (C);
         end;
      end if;
   end Complete_Production;

   function Pollution_Chance (C : City_Id; S : City_Stats) return Natural
   is
      CR    : City_Rec renames G.Cities (C);
      P     : constant Player_Id := CR.Owner;
      Prod  : Integer := Integer'Max (0, S.Shields - 20);
      Level : Natural := 0;
      Pop   : Integer;
   begin
      if CR.Buildings (Recycling_Center) then
         Prod := Prod / 3;
      end if;
      if Owns_Wonder (P, Hoover_Dam) then
         Prod := Prod / 2;   --  clean hydro power
      end if;
      if Has_Tech (P, Industrialization) then
         Level := 1;
      end if;
      if Has_Tech (P, Automobile) then
         Level := 2;
      end if;
      if Has_Tech (P, Mass_Production) then
         Level := 3;
      end if;
      Pop := CR.Size * Level / 4;
      if CR.Buildings (Mass_Transit) then
         Pop := 0;
      end if;
      return Natural (Integer'Min (100, Prod + Pop));
   end Pollution_Chance;

   function Pollution_Chance (C : City_Id) return Natural is
   begin
      return Pollution_Chance (C, Compute (C));
   end Pollution_Chance;

   procedure Pollute (C : City_Id; S : City_Stats) is
      CR : City_Rec renames G.Cities (C);
   begin
      if not Rng.Chance (Pollution_Chance (C, S)) then
         return;
      end if;
      for Try in 1 .. 12 loop
         declare
            I : constant Positive := Rng.Range_Int (2, Num_Radius);
            X : constant Integer := City_Tile_X (C, I);
            Y : constant Integer := City_Tile_Y (C, I);
         begin
            if On_Map (Y) and then Is_Land (X, Y)
              and then G.Map (X, Y).City = No_City
              and then not G.Map (X, Y).Pollution
            then
               G.Map (X, Y).Pollution := True;
               Message (CR.Owner, "Pollution near " & City_Name (C) & "!");
               return;
            end if;
         end;
      end loop;
   end Pollute;

   function Polluted_Tiles return Natural is
      N : Natural := 0;
   begin
      for Y in 0 .. Map_H - 1 loop
         for X in 0 .. Map_W - 1 loop
            if G.Map (X, Y).Pollution then
               N := N + 1;
            end if;
         end loop;
      end loop;
      return N;
   end Polluted_Tiles;

   function Warming_Trend return Integer is
      N : constant Natural := Polluted_Tiles;
   begin
      if N > Safe_Pollution then
         return (N - Safe_Pollution + 1) / 2;
      elsif N <= Safe_Pollution / 2 then
         return -2;
      else
         return 0;
      end if;
   end Warming_Trend;

   procedure Global_Warming is
      Changed : Natural := 0;
   begin
      G.Warmings := G.Warmings + 1;
      for Y in 0 .. Map_H - 1 loop
         for X in 0 .. Map_W - 1 loop
            declare
               T   : Tile_Rec renames G.Map (X, Y);
               Old : constant Terrain_Kind := T.Terrain;
            begin
               if T.Terrain /= Ocean and then T.City = No_City
                 and then Rng.Chance (if Is_Coastal (X, Y) then 12 else 5)
               then
                  case T.Terrain is
                     when Grassland =>
                        T.Terrain :=
                          (if Is_Coastal (X, Y) then Swamp else Desert);
                     when Plains  => T.Terrain := Desert;
                     when Forest  => T.Terrain := Jungle;
                     when Jungle  => T.Terrain := Swamp;
                     when Arctic  => T.Terrain := Tundra;
                     when Tundra  => T.Terrain := Plains;
                     when others  => null;
                  end case;
                  if T.Terrain /= Old then
                     T.Irrigation := False;
                     T.Mine := False;
                     T.Special := False;
                     Changed := Changed + 1;
                  end if;
               end if;
            end;
         end loop;
      end loop;
      Notify ("Global warming! The climate changes: deserts spread, "
              & "coasts turn to swamp and forests to jungle ("
              & Img (Changed) & " tiles changed).");
   end Global_Warming;

   procedure End_Round is
      M : constant Integer := G.Warming + Warming_Trend;
   begin
      if M >= 100 then
         G.Warming := 0;
         Global_Warming;
      else
         G.Warming := Natural (Integer'Max (0, M));
      end if;
   end End_Round;

   procedure Process_City (C : City_Id) is
      CR : City_Rec renames G.Cities (C);
      P  : constant Player_Index := CR.Owner;
      PR : Player_Rec renames G.Players (P);
      S  : City_Stats;
   begin
      if CR.Manual then
         Validate_Manual (C);
      else
         Assign_Workers (C);
      end if;
      S := Compute (C);
      if S.Disorder and then not CR.Disorder then
         Message (P, "Civil disorder in " & City_Name (C) & "!");
      elsif CR.Disorder and then not S.Disorder then
         Message (P, "Order restored in " & City_Name (C) & ".");
      end if;
      CR.Disorder := S.Disorder;

      --  celebrations ("We Love the King Day")
      declare
         Now : constant Boolean := Would_Celebrate (C, S);
      begin
         if Now and then not CR.Celebrating then
            Message (P, "The people of " & City_Name (C)
                     & " celebrate 'We Love the King Day'!");
         elsif CR.Celebrating and then not Now then
            Message (P, "The celebration in " & City_Name (C) & " is over.");
         end if;
         CR.Celebrating := Now;
      end;

      Pollute (C, S);

      --  food
      CR.Food := CR.Food + S.Food_Surplus;
      if CR.Celebrating and then PR.Gov in Republic | Democracy
        and then S.Food_Surplus >= 1 and then CR.Size < Max_Size (C)
      then
         --  rapture growth
         CR.Size := CR.Size + 1;
         CR.Food := Integer'Min (CR.Food, Food_Box (CR.Size));
         Message (P, City_Name (C) & " grows during the celebration.");
         Assign_Workers (C);
      elsif CR.Food >= Food_Box (CR.Size) then
         if CR.Size < Max_Size (C) then
            CR.Size := CR.Size + 1;
            if Has_Building (C, Granary) then
               CR.Food := Food_Box (CR.Size) / 2;
            else
               CR.Food := 0;
            end if;
            Assign_Workers (C);
         else
            CR.Food := Food_Box (CR.Size);
            if CR.Size = 8 and then G.Turn mod 10 = 0 then
               Message (P, City_Name (C) & " needs an Aqueduct to grow.");
            end if;
         end if;
      elsif CR.Food < 0 then
         declare
            Starved : Boolean := False;
         begin
            for U in Unit_Index loop
               if G.Units (U).Alive and then G.Units (U).Home = C
                 and then G.Units (U).Kind = Settlers
               then
                  Kill_Unit (U);
                  Message (P, "Famine in " & City_Name (C)
                           & ": Settlers lost.");
                  Starved := True;
                  exit;
               end if;
            end loop;
            if not Starved and then CR.Size > 1 then
               CR.Size := CR.Size - 1;
               Message (P, "Famine in " & City_Name (C) & "!");
               Assign_Workers (C);
            end if;
            CR.Food := 0;
         end;
      end if;

      --  shields
      if S.Shield_Surplus < 0 then
         --  disband the least valuable supported unit
         declare
            Worst   : Unit_Id := No_Unit;
            Worst_V : Integer := Integer'Last;
            V       : Integer;
         begin
            for U in Unit_Index loop
               if G.Units (U).Alive and then G.Units (U).Home = C then
                  declare
                     K : constant Unit_Kind := G.Units (U).Kind;
                  begin
                     V := 10 * (Unit_Table (K).Attack + Unit_Table (K).Defense)
                       * Unit_Table (K).HP / 10;
                     if Obsolete (P, K) then
                        V := V - 100;
                     end if;
                     if K = Settlers or else Is_Ship (U)
                       or else G.Units (U).Carried_By /= No_Unit
                     then
                        V := V + 1000;
                     end if;
                     if V < Worst_V then
                        Worst_V := V;
                        Worst := U;
                     end if;
                  end;
               end if;
            end loop;
            if Worst /= No_Unit then
               Message (P, City_Name (C) & " cannot support "
                        & Unit_Name (Worst) & "; unit disbanded.");
               Kill_Unit (Worst);
            end if;
         end;
      else
         CR.Shields := CR.Shields + S.Shield_Surplus;
      end if;
      if not CR.Prod.Is_Unit and then CR.Prod.Building = Space_Colony
        and then P /= Human
      then
         declare
            Cost : constant Positive := Prod_Cost (C, CR.Prod);
         begin
            if CR.Shields * 2 >= Cost
              and then (CR.Shields - S.Shield_Surplus) * 2 < Cost
            then
               Notify ("Intelligence report: the " & Civ_Name (P)
                       & " are half way to completing a Space Colony in "
                       & City_Name (C) & "!");
            end if;
         end;
      end if;
      Complete_Production (C);

      --  trade
      PR.Gold := PR.Gold + S.Tax - S.Building_Upkeep;
      PR.Bulbs := PR.Bulbs + S.Sci;
      if PR.Gold < 0 then
         for B in reverse Building_Kind loop
            if CR.Buildings (B) and then B not in Wonder_Kind
              and then B /= Palace
            then
               CR.Buildings (B) := False;
               PR.Gold := PR.Gold + Building_Table (B).Cost;
               Message (P, "Treasury empty: " & Img (Building_Table (B).Name)
                        & " in " & City_Name (C) & " sold.");
               exit;
            end if;
         end loop;
         if PR.Gold < 0 then
            PR.Gold := 0;
         end if;
      end if;
      CR.Bought := False;
   end Process_City;

   ------------------------------------------------------------------
   --  Science and government
   ------------------------------------------------------------------
   function Tech_Cost (P : Player_Index) return Positive is
      N    : constant Natural := Known_Count (P);
      Base : Integer := 16 + 10 * N + N * N / 10;
   begin
      if G.Players (P).Is_Human then
         case G.Difficulty is
            when 0      => Base := Base * 4 / 5;
            when 2      => Base := Base * 6 / 5;
            when others => null;
         end case;
      else
         case G.Difficulty is
            when 0      => Base := Base * 6 / 5;
            when 2      => Base := Base * 9 / 10;
            when others => null;
         end case;
      end if;
      return Positive'Max (1, Base);
   end Tech_Cost;

   function Can_Research (P : Player_Index; T : Tech_Kind) return Boolean is
   begin
      return T /= No_Tech and then not Has_Tech (P, T)
        and then Has_Tech (P, Tech_Table (T).Req1)
        and then Has_Tech (P, Tech_Table (T).Req2);
   end Can_Research;

   function Any_Research (P : Player_Index) return Boolean is
   begin
      for T in Real_Tech loop
         if Can_Research (P, T) then
            return True;
         end if;
      end loop;
      return False;
   end Any_Research;

   procedure Gain_Tech (P : Player_Index; T : Tech_Kind) is
      PR : Player_Rec renames G.Players (P);
   begin
      if T = No_Tech or else PR.Techs (T) then
         return;
      end if;
      PR.Techs (T) := True;
      if T = Railroad then
         for C in City_Index loop
            if G.Cities (C).Alive and then G.Cities (C).Owner = P then
               G.Map (G.Cities (C).X, G.Cities (C).Y).Railroad := True;
            end if;
         end loop;
      end if;
      if PR.Researching = T then
         PR.Researching := No_Tech;
      end if;
      if P = Human then
         Sound.Play (Sound.Tech_Fx);
         Message (Human, "You have discovered "
                  & Img (Tech_Table (T).Name) & "!");
      end if;
   end Gain_Tech;

   function Research_Income (P : Player_Index) return Integer is
      N : Integer := 0;
   begin
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner = P then
            N := N + Compute (C).Sci;
         end if;
      end loop;
      return N;
   end Research_Income;

   function Gold_Income (P : Player_Index) return Integer is
      N : Integer := 0;
      S : City_Stats;
   begin
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner = P then
            S := Compute (C);
            N := N + S.Tax - S.Building_Upkeep;
         end if;
      end loop;
      return N;
   end Gold_Income;

   function Can_Use_Gov (P : Player_Index; Gov : Government_Kind)
     return Boolean is
   begin
      return Gov /= Anarchy and then Has_Tech (P, Gov_Table (Gov).Tech);
   end Can_Use_Gov;

   procedure Clamp_Rates (P : Player_Index) is
      PR  : Player_Rec renames G.Players (P);
      Max : constant Natural := Gov_Table (PR.Gov).Max_Rate;
   begin
      if PR.Gov = Anarchy then
         return;
      end if;
      if PR.Tax > Max then
         PR.Tax := Max;
      end if;
      if PR.Lux > Max then
         PR.Lux := Max;
      end if;
      if PR.Tax + PR.Lux > 10 then
         PR.Lux := 10 - PR.Tax;
      end if;
      if 10 - PR.Tax - PR.Lux > Max then
         PR.Tax := 10 - PR.Lux - Max;
      end if;
   end Clamp_Rates;

   procedure Start_Revolution (P : Player_Index; Target : Government_Kind) is
      PR : Player_Rec renames G.Players (P);
   begin
      PR.Target_Gov := Target;
      if PR.Gov /= Anarchy then
         PR.Gov := Anarchy;
         PR.Anarchy_Turns := 2;
         Message (P, "Revolution! Your civilization falls into Anarchy.");
         if P /= Human then
            Message (Human, "The " & Civ_Name (P)
                     & " are in the middle of a revolution.");
         end if;
      end if;
   end Start_Revolution;

   ------------------------------------------------------------------
   --  Combat
   ------------------------------------------------------------------
   function Attack_Value (A : Unit_Id) return Float is
      V : Float := Float (Unit_Table (G.Units (A).Kind).Attack);
   begin
      if G.Units (A).Veteran then
         V := V * 1.5;
      end if;
      return V;
   end Attack_Value;

   function Defense_Value (D, A : Unit_Id) return Float is
      DR : Unit_Rec renames G.Units (D);
      T  : Tile_Rec renames G.Map (DR.X, DR.Y);
      V  : Float := Float (Unit_Table (DR.Kind).Defense);
      A_Land : constant Boolean :=
        A /= No_Unit and then not Is_Ship (A) and then not Is_Air (A);
   begin
      if V <= 0.0 then
         V := 0.5;
      end if;
      if DR.Kind = Fighter and then A /= No_Unit and then Is_Air (A) then
         V := V * 2.0;   --  interceptors
      end if;
      if Is_Air (D) and then T.City = No_City and then DR.Carried_By = No_Unit
      then
         --  in flight: no terrain or fortification bonus
         if DR.Veteran then
            V := V * 1.5;
         end if;
         return V;
      end if;
      if T.Terrain = Ocean then
         if not Is_Ship (D) then
            return V * 0.5;
         end if;
         if DR.Veteran then
            V := V * 1.5;
         end if;
         return V;
      end if;
      V := V * Float (Terrain_Table (T.Terrain).Defense) / 100.0;
      if T.River then
         V := V * 1.25;
      end if;
      if Is_Ship (D) then
         --  ships in port are poor defenders against land attacks
         return V * 0.5;
      end if;
      if DR.Order = Fortified or else T.City /= No_City then
         V := V * 1.5;
      end if;
      if DR.Veteran then
         V := V * 1.5;
      end if;
      if T.City /= No_City and then A_Land
        and then Has_Building (T.City, City_Walls)
      then
         V := V * 3.0;
      end if;
      if DR.Kind = Pikemen and then A /= No_Unit
        and then Unit_Table (G.Units (A).Kind).Horse
      then
         V := V * 2.0;
      end if;
      return V;
   end Defense_Value;

   function Best_Defender (X, Y : Integer; A : Unit_Id) return Unit_Id is
      Cur  : Unit_Id := G.Map (Wrap_X (X), Y).Units;
      Best : Unit_Id := No_Unit;
      BV   : Float := -1.0;
      V    : Float;
      Sea  : constant Boolean := G.Map (Wrap_X (X), Y).Terrain = Ocean;
   begin
      while Cur /= No_Unit loop
         V := Defense_Value (Cur, A) * Float (G.Units (Cur).HP)
           / Float (Max_HP (G.Units (Cur).Kind));
         if Sea and then Is_Ship (Cur) then
            V := V + 1000.0;
         end if;
         if V > BV then
            BV := V;
            Best := Cur;
         end if;
         Cur := G.Units (Cur).Next;
      end loop;
      return Best;
   end Best_Defender;

   function Win_Chance (A, D : Unit_Id) return Float is
      AV : constant Float := Attack_Value (A);
      DV : constant Float := Defense_Value (D, A);
      P  : Float;
      FA : constant Integer := Unit_Table (G.Units (A).Kind).FP;
      FD : constant Integer := Unit_Table (G.Units (D).Kind).FP;
      NA : constant Integer := (G.Units (D).HP + FA - 1) / FA; --  wins needed
      NB : constant Integer := (G.Units (A).HP + FD - 1) / FD; --  losses ok
      Prob : array (0 .. 60, 0 .. 60) of Float := (others => (others => 0.0));
      Total : Float := 0.0;
   begin
      if AV <= 0.0 then
         return 0.0;
      end if;
      P := AV / (AV + DV);
      --  Prob(i, j) = probability of reaching i wins and j losses
      Prob (0, 0) := 1.0;
      for I in 0 .. NA loop
         for J in 0 .. NB loop
            if I < NA and then J < NB then
               Prob (I + 1, J) := Prob (I + 1, J) + Prob (I, J) * P;
               Prob (I, J + 1) := Prob (I, J + 1) + Prob (I, J) * (1.0 - P);
            end if;
         end loop;
      end loop;
      for J in 0 .. NB - 1 loop
         Total := Total + Prob (NA, J);
      end loop;
      return Total;
   end Win_Chance;

   function Aloft (X, Y : Integer) return Boolean is
      T   : Tile_Rec renames G.Map (Wrap_X (X), Y);
      Cur : Unit_Id := T.Units;
   begin
      if T.City /= No_City or else Cur = No_Unit then
         return False;
      end if;
      while Cur /= No_Unit loop
         if not Is_Air (Cur) or else G.Units (Cur).Carried_By /= No_Unit then
            return False;
         end if;
         Cur := G.Units (Cur).Next;
      end loop;
      return True;
   end Aloft;

   function Can_Attack_Tile (U : Unit_Id; X, Y : Integer) return Boolean is
      UR : Unit_Rec renames G.Units (U);
   begin
      if Unit_Table (UR.Kind).Attack = 0 or else UR.Moves <= 0 then
         return False;
      end if;
      if Aloft (X, Y) and then UR.Kind /= Fighter then
         return False;   --  only fighters can engage aircraft in flight
      end if;
      if Is_Ship (U) or else Is_Air (U) then
         return True;
      end if;
      if G.Map (Wrap_X (X), Y).Terrain = Ocean then
         return False;
      end if;
      if G.Map (UR.X, UR.Y).Terrain = Ocean then
         return False;   --  no amphibious assaults
      end if;
      return True;
   end Can_Attack_Tile;

   function Enemy_Adjacent (P : Player_Index; X, Y : Integer) return Boolean
   is
   begin
      for D in 1 .. 8 loop
         declare
            NX : constant Integer := Wrap_X (X + Dir_DX (D));
            NY : constant Integer := Y + Dir_DY (D);
         begin
            if On_Map (NY) and then G.Map (NX, NY).Terrain /= Ocean
              and then G.Map (NX, NY).Units /= No_Unit
              and then At_War (P, G.Units (G.Map (NX, NY).Units).Owner)
            then
               return True;
            end if;
         end;
      end loop;
      return False;
   end Enemy_Adjacent;

   procedure Kill_Player (P : Player_Index) is
   begin
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Owner = P then
            Kill_Unit (U);
         end if;
      end loop;
      G.Players (P).Alive := False;
      if P = Human then
         Notify ("Your civilization has been destroyed!");
      else
         Notify ("The " & Civ_Name (P) & " civilization has been destroyed!");
      end if;
   end Kill_Player;

   procedure Check_Player (P : Player_Index) is
      Has_Settler : Boolean := False;
   begin
      if not G.Players (P).Alive or else P = Barbarian then
         return;
      end if;
      if City_Count (P) > 0 then
         return;
      end if;
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Owner = P
           and then G.Units (U).Kind = Settlers
         then
            Has_Settler := True;
         end if;
      end loop;
      if not Has_Settler then
         Kill_Player (P);
      end if;
   end Check_Player;

   procedure Capture_City (C : City_Id; U : Unit_Id) is
      CR  : City_Rec renames G.Cities (C);
      Old : constant Player_Index := CR.Owner;
      P   : constant Player_Index := G.Units (U).Owner;
      Loot : Integer;
      X   : constant Integer := CR.X;
      Y   : constant Integer := CR.Y;
      Name : constant String := City_Name (C);
   begin
      Place (U, X, Y);
      G.Units (U).Moves := 0;
      G.Units (U).Order := No_Order;
      if CR.Size <= 1 then
         Remove_City (C);
         if P = Human then
            Notify ("You destroyed " & Name & ".");
         elsif Old = Human then
            Notify ("The " & Civ_Name (P) & " destroyed " & Name & "!");
         end if;
         Check_Player (Old);
         return;
      end if;
      Change_Attitude (Old, P, -30);
      if Old /= Barbarian and then P /= Barbarian then
         Stat_Captures := Stat_Captures + 1;
      end if;
      Loot := G.Players (Old).Gold * CR.Size
        / Integer'Max (1, Total_Citizens (Old));
      G.Players (Old).Gold := G.Players (Old).Gold - Loot;
      G.Players (P).Gold := G.Players (P).Gold + Loot;

      --  release worked tiles
      for I in 2 .. Num_Radius loop
         if CR.Worked (I) and then On_Map (City_Tile_Y (C, I))
           and then G.Map (City_Tile_X (C, I), City_Tile_Y (C, I)).Worked_By
                    = C
         then
            G.Map (City_Tile_X (C, I), City_Tile_Y (C, I)).Worked_By :=
              No_City;
         end if;
      end loop;
      CR.Size := CR.Size - 1;
      CR.Owner := P;
      CR.Buildings (Palace) := False;
      for B in Building_Kind loop
         if B not in Wonder_Kind and then CR.Buildings (B)
           and then Rng.Chance (33)
         then
            CR.Buildings (B) := False;
         end if;
      end loop;
      CR.Shields := 0;
      CR.Food := 0;
      CR.Disorder := False;
      CR.Prod := (Is_Unit => True, Unit => Best_Defender_Kind (C),
                  Building => Barracks);
      CR.Needs_Choice := P = Human;
      for V in Unit_Index loop
         if G.Units (V).Alive and then G.Units (V).Home = C
           and then G.Units (V).Owner = Old
         then
            G.Units (V).Home := No_City;
         end if;
      end loop;
      Assign_Workers (C);

      --  steal a technology
      declare
         Cands : array (1 .. 64) of Tech_Kind := (others => No_Tech);
         N     : Natural := 0;
      begin
         for T in Real_Tech loop
            if Has_Tech (Old, T) and then not Has_Tech (P, T) then
               N := N + 1;
               Cands (N) := T;
            end if;
         end loop;
         if N > 0 then
            declare
               T : constant Tech_Kind := Cands (Rng.Range_Int (1, N));
            begin
               Gain_Tech (P, T);
               if P = Human then
                  Message (Human, "Scholars in " & Name & " teach you "
                           & Img (Tech_Table (T).Name) & ".");
               end if;
            end;
         end if;
      end;

      if P = Human then
         Sound.Play (Sound.Capture_Fx);
         Notify ("You captured " & Name & "! Plunder:" & Integer'Image (Loot)
                 & " gold.");
      elsif Old = Human then
         Sound.Play (Sound.Defeat_Fx);
         Notify ("The " & Civ_Name (P) & " captured " & Name & "!");
      else
         Message (Human, "The " & Civ_Name (P) & " captured " & Name
                  & " from the " & Civ_Name (Old) & ".");
      end if;
      Update_Visibility (P);
      Check_Player (Old);
   end Capture_City;

   ------------------------------------------------------------------
   --  Diplomats and spies
   ------------------------------------------------------------------
   function Is_Agent (U : Unit_Id) return Boolean is
     (G.Units (U).Kind in Diplomat | Spy);

   function Stealable (Thief, Victim : Player_Id) return Tech_Kind is
      Cands : array (1 .. 64) of Tech_Kind := (others => No_Tech);
      N     : Natural := 0;
   begin
      for T in Real_Tech loop
         if Has_Tech (Victim, T) and then not Has_Tech (Thief, T)
           and then N < Cands'Last
         then
            N := N + 1;
            Cands (N) := T;
         end if;
      end loop;
      if N = 0 then
         return No_Tech;
      end if;
      return Cands (Rng.Range_Int (1, N));
   end Stealable;

   function Incite_Cost (C : City_Id) return Natural is
      CR    : City_Rec renames G.Cities (C);
      Cap   : constant City_Id := Capital (CR.Owner);
      Bld   : Natural := 0;
      Units : constant Natural := Units_On (CR.X, CR.Y);
      Cost  : Float;
   begin
      for B in Building_Kind loop
         if CR.Buildings (B) then
            Bld := Bld + 1;
         end if;
      end loop;
      Cost := Float (CR.Size * 40 + Bld * 20 + Units * 25 + CR.Shields);
      if Cap = No_City or else CR.Owner = Barbarian then
         Cost := Cost * 0.5;
      else
         --  cities near their capital are much more loyal
         Cost := Cost * (1.0 + 6.0 / Float (1 + Dist (CR.X, CR.Y,
                                                      G.Cities (Cap).X,
                                                      G.Cities (Cap).Y)));
      end if;
      if CR.Disorder then
         Cost := Cost * 0.5;
      end if;
      return Natural (Cost);
   end Incite_Cost;

   function Can_Spy (U : Unit_Id; C : City_Id; A : Spy_Action)
     return Boolean
   is
      UR : Unit_Rec renames G.Units (U);
   begin
      if not UR.Alive or else not Is_Agent (U) or else UR.Moves <= 0
        or else C = No_City or else not G.Cities (C).Alive
        or else G.Cities (C).Owner = UR.Owner
        or else Dist (UR.X, UR.Y, G.Cities (C).X, G.Cities (C).Y) > 1
      then
         return False;
      end if;
      declare
         Q : constant Player_Index := G.Cities (C).Owner;
      begin
         case A is
            when Act_Embassy =>
               return Q /= Barbarian and then not G.Players (UR.Owner)
                                                  .Embassy (Q);
            when Act_Investigate | Act_Sabotage =>
               return True;
            when Act_Steal =>
               return not G.Cities (C).Stolen (UR.Owner)
                 and then Stealable (UR.Owner, Q) /= No_Tech;
            when Act_Incite =>
               return not G.Cities (C).Buildings (Palace)
                 and then G.Players (UR.Owner).Gold >= Incite_Cost (C);
         end case;
      end;
   end Can_Spy;

   function Spy_Odds (U : Unit_Id; C : City_Id) return Natural is
      Odds : Integer := (if G.Units (U).Kind = Spy then 85 else 65);
      Cur  : Unit_Id := G.Map (G.Cities (C).X, G.Cities (C).Y).Units;
   begin
      while Cur /= No_Unit loop
         if Is_Agent (Cur) then
            Odds := Odds - 30;   --  counter-espionage
            exit;
         end if;
         Cur := G.Units (Cur).Next;
      end loop;
      if G.Units (U).Veteran then
         Odds := Odds + 10;
      end if;
      return Natural (Integer'Max (5, Integer'Min (95, Odds)));
   end Spy_Odds;

   function City_Report (C : City_Id) return String is
      CR  : City_Rec renames G.Cities (C);
      Txt : Unbounded_String;
      Cur : Unit_Id := G.Map (CR.X, CR.Y).Units;
      N   : Natural := 0;
   begin
      Append (Txt, City_Name (C) & " (" & Civ_Name (CR.Owner) & "), size "
              & Img (CR.Size) & ". Building " & Prod_Name (CR.Prod) & " ("
              & Img (CR.Shields) & "/" & Img (Prod_Cost (C, CR.Prod))
              & "). Improvements: ");
      for B in Building_Kind loop
         if CR.Buildings (B) then
            Append (Txt, (if N > 0 then ", " else "")
                    & Img (Building_Table (B).Name));
            N := N + 1;
         end if;
      end loop;
      if N = 0 then
         Append (Txt, "none");
      end if;
      Append (Txt, ". Garrison: ");
      N := 0;
      while Cur /= No_Unit loop
         Append (Txt, (if N > 0 then ", " else "") & Unit_Name (Cur));
         N := N + 1;
         Cur := G.Units (Cur).Next;
      end loop;
      if N = 0 then
         Append (Txt, "none");
      end if;
      return To_String (Txt) & ".";
   end City_Report;

   --  Hand a city and everything in it to a new owner (incited revolt).
   procedure Transfer_City (C : City_Id; P : Player_Index) is
      CR  : City_Rec renames G.Cities (C);
      Old : constant Player_Index := CR.Owner;
      Cur : Unit_Id := G.Map (CR.X, CR.Y).Units;
   begin
      for I in 2 .. Num_Radius loop
         if CR.Worked (I) and then On_Map (City_Tile_Y (C, I))
           and then G.Map (City_Tile_X (C, I), City_Tile_Y (C, I)).Worked_By
                    = C
         then
            G.Map (City_Tile_X (C, I), City_Tile_Y (C, I)).Worked_By :=
              No_City;
         end if;
      end loop;
      CR.Owner := P;
      CR.Buildings (Palace) := False;
      CR.Disorder := False;
      CR.Celebrating := False;
      CR.Queue_Len := 0;
      CR.Routes := (others => No_City);
      CR.Needs_Choice := P = Human;
      --  the garrison changes sides
      while Cur /= No_Unit loop
         G.Units (Cur).Owner := P;
         G.Units (Cur).Home := C;
         G.Units (Cur).Job := Task_None;
         G.Units (Cur).Order := No_Order;
         G.Units (Cur).Sea_Target := False;
         Cur := G.Units (Cur).Next;
      end loop;
      for V in Unit_Index loop
         if G.Units (V).Alive and then G.Units (V).Home = C
           and then G.Units (V).Owner = Old
         then
            G.Units (V).Home := No_City;
         end if;
      end loop;
      Assign_Workers (C);
      Update_Visibility (P);
      if Old /= Barbarian then
         Update_Visibility (Old);
      end if;
      Check_Player (Old);
   end Transfer_City;

   --  The victim of a mission reacts.
   procedure Incident (P, Q : Player_Index; Anger : Natural;
                       War_Chance : Natural) is
   begin
      if Q = Barbarian then
         return;
      end if;
      Change_Attitude (Q, P, -Integer (Anger));
      if Q /= Human and then G.Players (Q).Relations (P) in Peace | Ceasefire
        and then Rng.Chance (War_Chance)
      then
         Declare_War (P => Q, Q => P);   --  the victim strikes back
      end if;
   end Incident;

   procedure Spy_Act (U : Unit_Id; C : City_Id; A : Spy_Action) is
      UR      : Unit_Rec renames G.Units (U);
      P       : constant Player_Index := UR.Owner;
      Q       : constant Player_Index := G.Cities (C).Owner;
      Name    : constant String := City_Name (C);
      Agent   : constant String := Unit_Name (U);
      Success : Boolean;

      procedure Tell (Text : String) is
      begin
         if P = Human then
            Notify (Text);
         end if;
      end Tell;

      procedure Victim (Text : String) is
      begin
         if Q = Human then
            Notify (Text);
         end if;
      end Victim;

      procedure Done (Survive_Chance : Natural) is
      begin
         if UR.Kind = Spy and then Rng.Chance (Survive_Chance) then
            UR.Moves := 0;
            UR.Veteran := True;
         else
            Kill_Unit (U);
         end if;
      end Done;
   begin
      if not Can_Spy (U, C, A) then
         return;
      end if;
      Stat_Missions (A) := Stat_Missions (A) + 1;
      case A is
         when Act_Embassy =>
            G.Players (P).Embassy (Q) := True;
            for O in City_Index loop
               if G.Cities (O).Alive and then G.Cities (O).Owner = Q then
                  Reveal (P, G.Cities (O).X, G.Cities (O).Y, 1);
               end if;
            end loop;
            Tell ("Embassy established with the " & Civ_Name (Q)
                  & " in " & Name & ". Their cities are now on your map and"
                  & " you can see their treasury and research.");
            Kill_Unit (U);
         when Act_Investigate =>
            Tell ("Your " & Agent & " reports: " & City_Report (C));
            Done (100);
         when Act_Steal =>
            Success := Rng.Chance (Spy_Odds (U, C));
            if Success then
               declare
                  T : constant Tech_Kind := Stealable (P, Q);
               begin
                  G.Cities (C).Stolen (P) := True;
                  Gain_Tech (P, T);
                  Tell ("Your " & Agent & " stole the secrets of "
                        & Img (Tech_Table (T).Name) & " from " & Name & "!");
                  Victim ("A " & Civ_Adj (P) & " " & Agent & " stole the "
                          & "secrets of " & Img (Tech_Table (T).Name)
                          & " from " & Name & "!");
               end;
               Done (50);
            else
               Tell ("Your " & Agent & " was caught in " & Name & ".");
               Victim ("A " & Civ_Adj (P) & " " & Agent & " was caught "
                       & "trying to steal secrets in " & Name & ".");
               Kill_Unit (U);
            end if;
            Incident (P, Q, (if Success then 20 else 12), 30);
         when Act_Sabotage =>
            Success := Rng.Chance (Spy_Odds (U, C));
            if Success then
               declare
                  Cands : array (1 .. 32) of Building_Kind;
                  N     : Natural := 0;
                  CR    : City_Rec renames G.Cities (C);
               begin
                  for B in Building_Kind loop
                     if CR.Buildings (B) and then B /= Palace
                       and then B not in Wonder_Kind and then N < Cands'Last
                     then
                        N := N + 1;
                        Cands (N) := B;
                     end if;
                  end loop;
                  if N = 0 or else Rng.Chance (50) then
                     CR.Shields := 0;
                     Tell ("Your " & Agent & " sabotaged production in "
                           & Name & ".");
                     Victim ("Saboteurs destroyed all production in "
                             & Name & "!");
                  else
                     declare
                        B : constant Building_Kind :=
                          Cands (Rng.Range_Int (1, N));
                     begin
                        CR.Buildings (B) := False;
                        Tell ("Your " & Agent & " destroyed the "
                              & Img (Building_Table (B).Name) & " in "
                              & Name & ".");
                        Victim ("Saboteurs destroyed the "
                                & Img (Building_Table (B).Name) & " in "
                                & Name & "!");
                     end;
                  end if;
               end;
               Done (40);
            else
               Tell ("Your " & Agent & " was caught in " & Name & ".");
               Kill_Unit (U);
            end if;
            Incident (P, Q, (if Success then 25 else 12), 40);
         when Act_Incite =>
            declare
               Cost : constant Natural := Incite_Cost (C);
            begin
               G.Players (P).Gold := G.Players (P).Gold - Cost;
               Kill_Unit (U);
               Transfer_City (C, P);
               if P = Human then
                  Sound.Play (Sound.Capture_Fx);
               end if;
               Tell ("The people of " & Name & " revolt and join you! (cost"
                     & Natural'Image (Cost) & " gold)");
               Victim ("Agents of the " & Civ_Name (P) & " incited a revolt "
                       & "in " & Name & ". The city is lost!");
               if Q /= Human and then P /= Human then
                  Message (Human, "The " & Civ_Name (P) & " incited a revolt"
                           & " in " & Name & ".");
               end if;
               Incident (P, Q, 40, 70);
            end;
      end case;
   end Spy_Act;

   function Diplomat_Arrives (U : Unit_Id; C : City_Id) return Boolean is
      Choice : Natural;
   begin
      if not G.Players (G.Units (U).Owner).Is_Human
        or else Diplomat_Choice = null
      then
         return False;
      end if;
      Choice := Diplomat_Choice (U, C);
      if Choice = 0 or else Choice > Spy_Action'Pos (Spy_Action'Last) + 1
      then
         return False;
      end if;
      Spy_Act (U, C, Spy_Action'Val (Choice - 1));
      return True;
   end Diplomat_Arrives;


   function Resolve_Attack (A : Unit_Id; X, Y : Integer) return Move_Result is
      D      : constant Unit_Id := Best_Defender (X, Y, A);
      AR     : Unit_Rec renames G.Units (A);
      AV     : constant Float := Attack_Value (A);
      DV     : constant Float := Defense_Value (D, A);
      P      : constant Float := AV / (AV + DV);
      FA     : constant Integer := Unit_Table (AR.Kind).FP;
      FD     : constant Integer := Unit_Table (G.Units (D).Kind).FP;
      AP     : constant Player_Index := AR.Owner;
      DP     : constant Player_Index := G.Units (D).Owner;
      A_Name : constant String := Unit_Name (A);
      D_Name : constant String := Unit_Name (D);
      In_City : constant Boolean := G.Map (X, Y).City /= No_City;
   begin
      AR.Moves := Integer'Max (0, AR.Moves - 3);
      AR.Order := No_Order;
      Stat_Attacks := Stat_Attacks + 1;
      while AR.HP > 0 and then G.Units (D).HP > 0 loop
         if Rng.Uniform < P then
            G.Units (D).HP := G.Units (D).HP - FA;
         else
            AR.HP := AR.HP - FD;
         end if;
      end loop;

      if AR.HP > 0 then
         Stat_Attack_Wins := Stat_Attack_Wins + 1;
         --  attacker won
         if not AR.Veteran and then Rng.Chance (50) then
            AR.Veteran := True;
         end if;
         if In_City then
            Kill_Unit (D);
         else
            --  the whole stack dies
            declare
               Killed : Natural := 0;
            begin
               while G.Map (X, Y).Units /= No_Unit loop
                  Kill_Unit (G.Map (X, Y).Units);
                  Killed := Killed + 1;
               end loop;
               if Killed > 1 and then (AP = Human or else DP = Human) then
                  Message (Human, Img (Killed) & " units destroyed.");
               end if;
            end;
         end if;
         if DP = Barbarian and then AP /= Barbarian then
            G.Players (AP).Gold := G.Players (AP).Gold + 10;
         end if;
         if AP = Human then
            Sound.Play (Sound.Victory_Fx);
         elsif DP = Human then
            Sound.Play (Sound.Defeat_Fx);
         end if;
         if AP = Human then
            Message (Human, "Your " & A_Name & " defeated the "
                     & Civ_Adj (DP) & " " & D_Name
                     & (if DP = Barbarian then " (+10 gold bounty)" else "")
                     & ".");
         elsif DP = Human then
            Message (Human, "Your " & D_Name & " was destroyed by "
                     & Civ_Adj (AP) & " " & A_Name & ".");
         end if;
         Update_Visibility (DP);
         Check_Player (DP);
         return Attacked_Won;
      else
         if not G.Units (D).Veteran and then Rng.Chance (50) then
            G.Units (D).Veteran := True;
         end if;
         Kill_Unit (A);
         if AP = Human then
            Sound.Play (Sound.Defeat_Fx);
         elsif DP = Human then
            Sound.Play (Sound.Victory_Fx);
         end if;
         if AP = Human then
            Message (Human, "Your " & A_Name & " was destroyed attacking "
                     & Civ_Adj (DP) & " " & D_Name & ".");
         elsif DP = Human then
            Message (Human, "Your " & D_Name & " defeated an attacking "
                     & Civ_Adj (AP) & " " & A_Name & ".");
         end if;
         Update_Visibility (AP);
         return Attacked_Lost;
      end if;
   end Resolve_Attack;

   ------------------------------------------------------------------
   --  Huts
   ------------------------------------------------------------------
   procedure Enter_Hut (U : Unit_Id) is
      UR : Unit_Rec renames G.Units (U);
      P  : constant Player_Index := UR.Owner;
      R  : constant Integer := Rng.Range_Int (1, 100);
   begin
      G.Map (UR.X, UR.Y).Hut := False;
      if R <= 35 then
         declare
            Amount : constant Integer := 25 * Rng.Range_Int (1, 3);
         begin
            G.Players (P).Gold := G.Players (P).Gold + Amount;
            Message (P, "You find" & Integer'Image (Amount)
                     & " gold in the ruins.");
         end;
      elsif R <= 60 then
         declare
            Cands : array (1 .. 64) of Tech_Kind := (others => No_Tech);
            N     : Natural := 0;
         begin
            for T in Real_Tech loop
               if Can_Research (P, T) then
                  N := N + 1;
                  Cands (N) := T;
               end if;
            end loop;
            if N > 0 then
               declare
                  T : constant Tech_Kind := Cands (Rng.Range_Int (1, N));
               begin
                  Message (P, "Wise men in the village teach you "
                           & Img (Tech_Table (T).Name) & ".");
                  Gain_Tech (P, T);
               end;
            else
               G.Players (P).Gold := G.Players (P).Gold + 50;
               Message (P, "You find 50 gold.");
            end if;
         end;
      elsif R <= 85 then
         declare
            K : Unit_Kind;
            V : Unit_Id;
         begin
            case Rng.Range_Int (1, 4) is
               when 1      => K := Horsemen;
               when 2      => K := Archers;
               when 3      => K := Legion;
               when others => K := Phalanx;
            end case;
            V := Create_Unit (P, K, UR.X, UR.Y);
            if V /= No_Unit then
               Message (P, "A band of mercenaries (" & Unit_Name (V)
                        & ") joins you.");
            end if;
         end;
      elsif R <= 92 then
         declare
            V : constant Unit_Id := Create_Unit (P, Settlers, UR.X, UR.Y);
         begin
            if V /= No_Unit then
               Message (P, "A friendly tribe of Settlers joins you.");
            end if;
         end;
      else
         Message (P, "The village is long abandoned.");
      end if;
   end Enter_Hut;

   ------------------------------------------------------------------
   --  Movement
   ------------------------------------------------------------------
   function SDI_Protects (P : Player_Index; X, Y : Integer) return City_Id is
   begin
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner /= P
           and then G.Cities (C).Buildings (SDI_Defense)
           and then Dist (G.Cities (C).X, G.Cities (C).Y, X, Y) <= 3
         then
            return C;
         end if;
      end loop;
      return No_City;
   end SDI_Protects;

   procedure Detonate (U : Unit_Id; X, Y : Integer) is
      P      : constant Player_Index := G.Units (U).Owner;
      Shield : constant City_Id := SDI_Protects (P, X, Y);
      Hit    : Flag_Array := (others => False);
      Target : constant City_Id := G.Map (X, Y).City;
      Name   : constant String :=
        (if Target /= No_City then City_Name (Target)
         else "the " & Civ_Adj (Tile_Owner (X, Y)) & " army");
      Killed : Natural := 0;
   begin
      Kill_Unit (U);
      if Shield /= No_City then
         Notify ("The SDI Defense of " & City_Name (Shield)
                 & " destroyed a " & Civ_Adj (P) & " nuclear missile!");
         Change_Attitude (G.Cities (Shield).Owner, P, -20);
         return;
      end if;
      G.Nukes_Used := G.Nukes_Used + 1;
      Sound.Play (Sound.Defeat_Fx);
      for DY in -1 .. 1 loop
         for DX in -1 .. 1 loop
            declare
               TX : constant Integer := Wrap_X (X + DX);
               TY : constant Integer := Y + DY;
            begin
               if On_Map (TY) then
                  declare
                     T : Tile_Rec renames G.Map (TX, TY);
                  begin
                     while T.Units /= No_Unit loop
                        Hit (G.Units (T.Units).Owner) := True;
                        Kill_Unit (T.Units);
                        Killed := Killed + 1;
                     end loop;
                     if T.City /= No_City then
                        declare
                           CR : City_Rec renames G.Cities (T.City);
                        begin
                           Hit (CR.Owner) := True;
                           CR.Size := Integer'Max (1, CR.Size / 2);
                           CR.Food := 0;
                           Assign_Workers (T.City);
                        end;
                     end if;
                     if T.Terrain /= Ocean and then T.City = No_City
                       and then Rng.Chance (60)
                     then
                        T.Pollution := True;   --  fallout
                     end if;
                  end;
               end if;
            end;
         end loop;
      end loop;
      Notify ("A " & Civ_Adj (P) & " nuclear weapon has struck " & Name
              & "! " & Img (Killed) & " units destroyed and the city"
              & " population halved. The world is horrified.");
      for Q in Player_Index loop
         if Q /= P and then G.Players (Q).Alive then
            Change_Attitude (Q, P, (if Hit (Q) then -60 else -30));
         end if;
      end loop;
      for Q in Player_Index loop
         if Hit (Q) then
            Update_Visibility (Q);
            Check_Player (Q);
         end if;
      end loop;
      Update_Visibility (P);
   end Detonate;

   function Move (U : Unit_Id; NX, NY : Integer) return Move_Result is
      UR   : Unit_Rec renames G.Units (U);
      P    : constant Player_Index := UR.Owner;
      X    : constant Integer := Wrap_X (NX);
      Y    : constant Integer := NY;
      Full : constant Integer := Full_Moves (U);
      Own  : Player_Id;
      MC   : Integer;
      Ship : Unit_Id := No_Unit;
   begin
      if not UR.Alive then
         return Blocked;
      end if;
      if UR.Moves <= 0 then
         return No_Moves;
      end if;
      if not On_Map (Y) or else Dist (UR.X, UR.Y, X, Y) /= 1 then
         return Blocked;
      end if;

      Own := Tile_Owner (X, Y);
      if UR.Kind in Diplomat | Spy and then G.Map (X, Y).City /= No_City
        and then Own /= P
      then
         if Diplomat_Arrives (U, G.Map (X, Y).City) then
            return Spy_Done;
         end if;
         return Blocked;
      end if;
      if UR.Kind = Caravan and then G.Map (X, Y).City /= No_City
        and then Own /= P and then not At_War (P, Own)
      then
         if Caravan_Arrives (U, G.Map (X, Y).City) then
            return Trade_Done;
         end if;
         return Blocked;
      end if;
      if Own /= No_Player and then Own /= P then
         if not At_War (P, Own) then
            return Need_War;
         end if;
         if UR.Kind = Nuclear then
            if Aloft (X, Y) then
               return Blocked;
            end if;
            Detonate (U, X, Y);
            return Nuked;
         end if;
         if G.Map (X, Y).Units /= No_Unit then
            if not Can_Attack_Tile (U, X, Y) then
               return Blocked;
            end if;
            return Resolve_Attack (U, X, Y);
         elsif G.Map (X, Y).City /= No_City and then Is_Military (U)
           and then not Is_Ship (U) and then not Is_Air (U)
           and then G.Map (UR.X, UR.Y).Terrain /= Ocean
         then
            Capture_City (G.Map (X, Y).City, U);
            return Captured;
         else
            return Blocked;
         end if;
      end if;

      if not Terrain_Ok (U, X, Y) then
         if not Is_Ship (U) and then G.Map (X, Y).Terrain = Ocean then
            Ship := Free_Ship_At (P, X, Y);
            if Ship = No_Unit then
               return Bad_Terrain;
            end if;
         else
            return Bad_Terrain;
         end if;
      end if;

      if Is_Air (U) and then G.Map (X, Y).Terrain = Ocean then
         Ship := Free_Ship_At (P, X, Y, For_Air => True);   --  land on it
      end if;

      --  zone of control
      if not Is_Ship (U) and then not Is_Air (U) and then UR.Kind /= Explorer
        and then G.Map (UR.X, UR.Y).Terrain /= Ocean
        and then Own /= P
        and then Enemy_Adjacent (P, UR.X, UR.Y)
        and then Enemy_Adjacent (P, X, Y)
      then
         return Zoc_Blocked;
      end if;

      MC := Move_Cost (U, UR.X, UR.Y, X, Y);
      if Ship /= No_Unit then
         MC := 3;
      end if;
      if UR.Moves < MC and then UR.Moves < Full then
         if Rng.Uniform * Float (MC) >= Float (UR.Moves) then
            UR.Moves := 0;
            return No_Moves;
         end if;
      end if;
      UR.Moves := Integer'Max (0, UR.Moves - MC);

      if Ship /= No_Unit then
         UR.Carried_By := Ship;
         if not Is_Air (U) then
            UR.Order := Sentry;
         end if;
      elsif not Is_Ship (U) then
         UR.Carried_By := No_Unit;
      end if;
      if UR.Order = Fortified or else (UR.Order = Sentry and then Ship = No_Unit)
      then
         UR.Order := No_Order;
      end if;
      Place (U, X, Y);
      if G.Map (X, Y).Hut and then not Is_Ship (U) and then not Is_Air (U)
      then
         Enter_Hut (U);
      end if;
      Update_Visibility (P);
      if UR.Kind = Caravan and then G.Map (X, Y).City /= No_City
        and then Caravan_Arrives (U, G.Map (X, Y).City)
      then
         return Trade_Done;
      end if;
      return Moved;
   end Move;

   ------------------------------------------------------------------
   --  Caravans and trade routes
   ------------------------------------------------------------------
   function Base_Trade (C : City_Id) return Integer is
      CR : City_Rec renames G.Cities (C);
      N  : Integer := 0;
   begin
      for I in 1 .. Num_Radius loop
         if CR.Worked (I) and then On_Map (City_Tile_Y (C, I)) then
            N := N + Tile_Yield (City_Tile_X (C, I), City_Tile_Y (C, I),
                                 CR.Owner, C).Trade;
         end if;
      end loop;
      return N;
   end Base_Trade;

   function Route_Trade (C, Partner : City_Id) return Integer is
      V : Integer := (Base_Trade (C) + Base_Trade (Partner) + 4) / 8;
   begin
      if G.Cities (C).Owner /= G.Cities (Partner).Owner then
         V := V + V / 2;
      end if;
      return Integer'Max (1, V);
   end Route_Trade;

   function Route_Count (C : City_Id) return Natural is
      N : Natural := 0;
   begin
      for R of G.Cities (C).Routes loop
         if R /= No_City and then G.Cities (R).Alive then
            N := N + 1;
         end if;
      end loop;
      return N;
   end Route_Count;

   function Has_Route (C, T : City_Id) return Boolean is
   begin
      for R of G.Cities (C).Routes loop
         if R = T then
            return True;
         end if;
      end loop;
      return False;
   end Has_Route;

   procedure Add_Route (C, T : City_Id) is
      CR : City_Rec renames G.Cities (C);
   begin
      for I in CR.Routes'Range loop
         if CR.Routes (I) = No_City or else not G.Cities (CR.Routes (I)).Alive
         then
            CR.Routes (I) := T;
            return;
         end if;
      end loop;
   end Add_Route;

   function Can_Trade_Route (U : Unit_Id; T : City_Id) return Boolean is
      UR : Unit_Rec renames G.Units (U);
      H  : constant City_Id := UR.Home;
   begin
      return UR.Kind = Caravan and then T /= No_City
        and then G.Cities (T).Alive
        and then H /= No_City and then H /= T and then G.Cities (H).Alive
        and then G.Cities (H).Owner = UR.Owner
        and then Dist (G.Cities (H).X, G.Cities (H).Y,
                       G.Cities (T).X, G.Cities (T).Y) >= 9
        and then not Has_Route (H, T)
        and then Route_Count (H) < Max_Routes;
   end Can_Trade_Route;

   function Route_Bonus (U : Unit_Id; T : City_Id) return Integer is
      H : constant City_Id := G.Units (U).Home;
      D : constant Natural := Dist (G.Cities (H).X, G.Cities (H).Y,
                                    G.Cities (T).X, G.Cities (T).Y);
      V : Integer := (D + 10) * (Base_Trade (H) + Base_Trade (T) + 2) / 12;
   begin
      if G.Cities (T).Owner /= G.Units (U).Owner then
         V := V * 2;
      end if;
      return V;
   end Route_Bonus;

   procedure Establish_Route (U : Unit_Id; T : City_Id) is
      P     : constant Player_Index := G.Units (U).Owner;
      H     : constant City_Id := G.Units (U).Home;
      Bonus : constant Integer := Route_Bonus (U, T);
   begin
      if not Can_Trade_Route (U, T) then
         return;
      end if;
      G.Players (P).Gold := G.Players (P).Gold + Bonus;
      G.Players (P).Bulbs := G.Players (P).Bulbs + Bonus;
      Add_Route (H, T);
      if G.Cities (T).Owner = P and then not Has_Route (T, H)
        and then Route_Count (T) < Max_Routes
      then
         Add_Route (T, H);
      end if;
      Message (P, "Trade route established between " & City_Name (H)
               & " and " & City_Name (T) & ". Revenue:" & Integer'Image (Bonus)
               & " gold and" & Integer'Image (Bonus) & " bulbs.");
      Kill_Unit (U);
   end Establish_Route;

   function Can_Help_Wonder (U : Unit_Id; T : City_Id) return Boolean is
   begin
      return G.Units (U).Kind = Caravan and then T /= No_City
        and then G.Cities (T).Alive
        and then G.Cities (T).Owner = G.Units (U).Owner
        and then not G.Cities (T).Prod.Is_Unit
        and then G.Cities (T).Prod.Building in Wonder_Kind
        and then G.Cities (T).Prod.Building /= Space_Colony;
   end Can_Help_Wonder;

   procedure Help_Wonder (U : Unit_Id; T : City_Id) is
   begin
      if not Can_Help_Wonder (U, T) then
         return;
      end if;
      G.Cities (T).Shields := G.Cities (T).Shields
        + Unit_Table (Caravan).Cost;
      Message (G.Units (U).Owner, "Caravan helps build "
               & Prod_Name (G.Cities (T).Prod) & " in " & City_Name (T)
               & ".");
      Kill_Unit (U);
   end Help_Wonder;

   function Caravan_Arrives (U : Unit_Id; T : City_Id) return Boolean is
      Can_R : constant Boolean := Can_Trade_Route (U, T);
      Can_W : constant Boolean := Can_Help_Wonder (U, T);
   begin
      if not G.Players (G.Units (U).Owner).Is_Human
        or else Caravan_Choice = null
        or else not (Can_R or else Can_W)
      then
         return False;
      end if;
      case Caravan_Choice (U, T, Can_R, Can_W) is
         when 1 =>
            Establish_Route (U, T);
            return not G.Units (U).Alive;
         when 2 =>
            Help_Wonder (U, T);
            return not G.Units (U).Alive;
         when others =>
            return False;
      end case;
   end Caravan_Arrives;

   ------------------------------------------------------------------
   --  Settlers
   ------------------------------------------------------------------
   function Can_Found (U : Unit_Id) return Boolean is
      UR : Unit_Rec renames G.Units (U);
   begin
      if UR.Kind /= Settlers or else UR.Moves <= 0 then
         return False;
      end if;
      if G.Map (UR.X, UR.Y).Terrain = Ocean then
         return False;
      end if;
      for C in City_Index loop
         if G.Cities (C).Alive
           and then Dist (UR.X, UR.Y, G.Cities (C).X, G.Cities (C).Y) < 2
         then
            return False;
         end if;
      end loop;
      return True;
   end Can_Found;

   procedure Found_City (U : Unit_Id) is
      UR : Unit_Rec renames G.Units (U);
      C  : City_Id;
      P  : constant Player_Index := UR.Owner;
   begin
      if not Can_Found (U) then
         return;
      end if;
      C := Create_City (P, UR.X, UR.Y);
      if C = No_City then
         return;
      end if;
      Kill_Unit (U);
      Assign_Workers (C);
      --  a neighbour may have lost the new centre tile: let it reassign
      for O in City_Index loop
         if O /= C and then G.Cities (O).Alive
           and then Dist (G.Cities (O).X, G.Cities (O).Y,
                          G.Cities (C).X, G.Cities (C).Y) <= 4
         then
            if G.Cities (O).Manual then
               Validate_Manual (O);
            else
               Assign_Workers (O);
            end if;
         end if;
      end loop;
      G.Cities (C).Prod := (Is_Unit => True, Unit => Warriors,
                            Building => Barracks);
      Message (P, "The city of " & City_Name (C) & " is founded.");
      if P = Human then
         Sound.Play (Sound.City_Fx);
      end if;
      Update_Visibility (P);
   end Found_City;

   function Can_Work (U : Unit_Id; O : Work_Order) return Boolean is
      UR   : Unit_Rec renames G.Units (U);
      T    : Tile_Rec renames G.Map (UR.X, UR.Y);
      Info : Terrain_Info renames Terrain_Table (T.Terrain);
   begin
      if UR.Kind /= Settlers or else T.Terrain = Ocean then
         return False;
      end if;
      case O is
         when Build_Road =>
            return not T.Road and then T.City = No_City
              and then (not T.River or else Has_Tech (UR.Owner,
                                                      Bridge_Building));
         when Build_Railroad =>
            return T.Road and then not T.Railroad and then T.City = No_City
              and then Has_Tech (UR.Owner, Railroad);
         when Build_Irrigation =>
            if T.City /= No_City then
               return False;
            end if;
            if Info.Irr_Result /= T.Terrain then
               return True;
            end if;
            return Info.Irr_Bonus > 0 and then not T.Irrigation
              and then Has_Water_Access (UR.X, UR.Y);
         when Build_Mine =>
            return Info.Mine_Bonus > 0 and then not T.Mine
              and then T.City = No_City;
         when Clean_Up =>
            return T.Pollution;
      end case;
   end Can_Work;

   procedure Start_Work (U : Unit_Id; O : Work_Order) is
      UR : Unit_Rec renames G.Units (U);
   begin
      if not Can_Work (U, O) then
         return;
      end if;
      UR.Order := O;
      UR.Work_Left := Integer'Max (1, Work_Turns (G.Map (UR.X, UR.Y).Terrain,
                                                  O));
      UR.Moves := 0;
   end Start_Work;

   procedure Finish_Work (U : Unit_Id) is
      UR   : Unit_Rec renames G.Units (U);
      T    : Tile_Rec renames G.Map (UR.X, UR.Y);
      Info : Terrain_Info renames Terrain_Table (T.Terrain);
      O    : constant Order_Kind := UR.Order;
      Cur  : Unit_Id;
   begin
      case O is
         when Build_Road =>
            T.Road := True;
         when Build_Railroad =>
            T.Railroad := True;
         when Build_Irrigation =>
            if Info.Irr_Result /= T.Terrain then
               T.Terrain := Info.Irr_Result;
               T.Mine := False;
            else
               T.Irrigation := True;
               T.Mine := False;
            end if;
         when Build_Mine =>
            T.Mine := True;
            T.Irrigation := False;
         when Clean_Up =>
            T.Pollution := False;
         when others =>
            null;
      end case;
      --  others doing the same job on this tile are done too
      Cur := T.Units;
      while Cur /= No_Unit loop
         if G.Units (Cur).Order = O then
            G.Units (Cur).Order := No_Order;
            G.Units (Cur).Work_Left := 0;
         end if;
         Cur := G.Units (Cur).Next;
      end loop;
   end Finish_Work;

   --  The best currently available unit that replaces K.
   function Upgrade_Target (P : Player_Id; K : Unit_Kind) return Unit_Kind is
      type Chain is array (Positive range <>) of Unit_Kind;
      Foot    : constant Chain := (Warriors, Phalanx, Pikemen, Musketeers,
                                   Riflemen, Mech_Inf);
      Shoot   : constant Chain := (Archers, Legion, Musketeers, Riflemen,
                                   Mech_Inf);
      Mounted : constant Chain := (Horsemen, Chariot, Knights, Armor);
      Siege   : constant Chain := (Catapult, Cannon, Artillery);
      Sail    : constant Chain := (Trireme, Caravel, Frigate, Transport);
      Iron    : constant Chain := (Ironclad, Destroyer);
      Agents  : constant Chain := (Diplomat, Spy);

      function Walk (C : Chain) return Unit_Kind is
         Pos  : Natural := 0;
         Best : Unit_Kind := K;
      begin
         for I in C'Range loop
            if C (I) = K then
               Pos := I;
            end if;
         end loop;
         if Pos = 0 then
            return K;
         end if;
         for I in Pos + 1 .. C'Last loop
            if Has_Tech (P, Unit_Table (C (I)).Tech)
              and then not Obsolete (P, C (I))
            then
               Best := C (I);
            end if;
         end loop;
         return Best;
      end Walk;
   begin
      case K is
         when Warriors | Phalanx | Pikemen | Musketeers | Riflemen =>
            return Walk (Foot);
         when Archers | Legion                => return Walk (Shoot);
         when Horsemen | Chariot | Knights    => return Walk (Mounted);
         when Catapult | Cannon               => return Walk (Siege);
         when Trireme | Caravel | Frigate     => return Walk (Sail);
         when Ironclad                        => return Walk (Iron);
         when Diplomat                        => return Walk (Agents);
         when others                          => return K;
      end case;
   end Upgrade_Target;

   function Upgrade_Cost (U : Unit_Id) return Natural is
      K : constant Unit_Kind := G.Units (U).Kind;
      T : constant Unit_Kind := Upgrade_Target (G.Units (U).Owner, K);
   begin
      if T = K then
         return 0;
      end if;
      return Natural'Max
        (20, 2 * (Unit_Table (T).Cost - Unit_Table (K).Cost) + 10);
   end Upgrade_Cost;

   function Can_Upgrade (U : Unit_Id) return Boolean is
      UR : Unit_Rec renames G.Units (U);
      C  : constant City_Id := City_At (UR.X, UR.Y);
   begin
      return UR.Alive and then C /= No_City
        and then G.Cities (C).Owner = UR.Owner
        and then UR.Carried_By = No_Unit
        and then Upgrade_Target (UR.Owner, UR.Kind) /= UR.Kind
        and then G.Players (UR.Owner).Gold >= Upgrade_Cost (U);
   end Can_Upgrade;

   procedure Upgrade (U : Unit_Id) is
      UR   : Unit_Rec renames G.Units (U);
      Cost : constant Natural := Upgrade_Cost (U);
      Old  : constant String := Unit_Name (U);
   begin
      if not Can_Upgrade (U) then
         return;
      end if;
      G.Players (UR.Owner).Gold := G.Players (UR.Owner).Gold - Cost;
      UR.Kind := Upgrade_Target (UR.Owner, UR.Kind);
      UR.HP := Max_HP (UR.Kind);
      UR.Veteran := False;
      UR.Moves := 0;
      Message (UR.Owner, Old & " upgraded to " & Unit_Name (U) & " for"
               & Natural'Image (Cost) & " gold.");
   end Upgrade;

   procedure Fortify (U : Unit_Id) is
      UR : Unit_Rec renames G.Units (U);
   begin
      if Is_Military (U) and then not Is_Ship (U) then
         UR.Order := Fortified;
      else
         UR.Order := Sentry;
      end if;
      UR.Moves := 0;
   end Fortify;

   procedure Disband (U : Unit_Id) is
      UR : Unit_Rec renames G.Units (U);
      C  : constant City_Id := City_At (UR.X, UR.Y);
   begin
      if C /= No_City and then G.Cities (C).Owner = UR.Owner then
         G.Cities (C).Shields := G.Cities (C).Shields
           + Unit_Table (UR.Kind).Cost / 2;
      end if;
      Kill_Unit (U);
   end Disband;

   ------------------------------------------------------------------
   --  Automated movement
   ------------------------------------------------------------------
   function Move_Towards (U : Unit_Id; Tx, Ty : Integer;
                          Known_Only : Boolean := False) return Path_Status
   is
      NX, NY : Integer;
      R      : Move_Result;
      Guard  : Natural := 0;
      Dest_X : constant Integer := Wrap_X (Tx);
   begin
      loop
         if not G.Units (U).Alive then
            return Stuck;
         end if;
         if G.Units (U).X = Dest_X and then G.Units (U).Y = Ty then
            return Arrived;
         end if;
         if G.Units (U).Moves <= 0 then
            return Underway;
         end if;
         Guard := Guard + 1;
         if Guard > 12 then
            return Underway;
         end if;
         Paths.Flood (U, 2000, Dest_X, Ty, Known_Only);
         if not Paths.First_Step (Dest_X, Ty, NX, NY) then
            return Stuck;
         end if;
         declare
            Own : constant Player_Id := Tile_Owner (NX, NY);
         begin
            if Own /= No_Player and then Own /= G.Units (U).Owner then
               return Stuck;
            end if;
         end;
         R := Move (U, NX, NY);
         case R is
            when Moved =>
               null;
            when No_Moves =>
               return Underway;
            when others =>
               return Stuck;
         end case;
      end loop;
   end Move_Towards;

   procedure Do_Goto (U : Unit_Id) is
      UR : Unit_Rec renames G.Units (U);
      S  : Path_Status;
   begin
      S := Move_Towards (U, UR.Goto_X, UR.Goto_Y,
                         Known_Only => G.Players (UR.Owner).Is_Human);
      if not G.Units (U).Alive then
         return;
      end if;
      case S is
         when Arrived =>
            UR.Order := No_Order;
         when Stuck =>
            UR.Order := No_Order;
            Message (UR.Owner, Unit_Name (U)
                     & " cannot reach its destination.");
         when Underway =>
            null;
      end case;
   end Do_Goto;

   function Explore_Step (U : Unit_Id) return Boolean is
      UR     : Unit_Rec renames G.Units (U);
      P      : constant Player_Index := UR.Owner;
      Best_X : Integer := -1;
      Best_Y : Integer := -1;
      Best_V : Integer := Integer'Last;
      Cnt    : Natural;
      S      : Path_Status;
   begin
      Paths.Flood (U, 400);
      for X in 0 .. Map_W - 1 loop
         for Y in 0 .. Map_H - 1 loop
            if Paths.Cost (X, Y) > 0 and then Paths.Cost (X, Y) < Paths.Unreachable
              and then Tile_Owner (X, Y) = No_Player
            then
               Cnt := 0;
               for D in 1 .. 8 loop
                  if On_Map (Y + Dir_DY (D))
                    and then not Explored (P, X + Dir_DX (D), Y + Dir_DY (D))
                  then
                     Cnt := Cnt + 1;
                  end if;
               end loop;
               if Cnt > 0 then
                  declare
                     V : constant Integer := Paths.Cost (X, Y) * 4 - Cnt;
                  begin
                     if V < Best_V then
                        Best_V := V;
                        Best_X := X;
                        Best_Y := Y;
                     end if;
                  end;
               end if;
            end if;
         end loop;
      end loop;
      if Best_X < 0 then
         return False;
      end if;
      S := Move_Towards (U, Best_X, Best_Y);
      return S /= Stuck;
   end Explore_Step;

   function Improvement_Value
     (X, Y : Integer; P : Player_Index; O : out Work_Order) return Integer
   is
      T     : Tile_Rec renames G.Map (X, Y);
      Info  : Terrain_Info renames Terrain_Table (T.Terrain);
      Saved : constant Tile_Rec := T;
      Base  : Yield;
      Best  : Integer := 0;

      procedure Try (Ord : Work_Order) is
         N : Yield;
         V : Integer;
      begin
         case Ord is
            when Build_Road =>
               if T.Road or else not Info.Road_Trade
                 or else (T.River and then not Has_Tech (P, Bridge_Building))
               then
                  return;
               end if;
               T.Road := True;
            when Build_Railroad =>
               if not T.Road or else T.Railroad
                 or else not Has_Tech (P, Railroad)
               then
                  return;
               end if;
               T.Railroad := True;
            when Build_Irrigation =>
               if Info.Irr_Bonus = 0 or else T.Irrigation or else T.Mine
                 or else not Has_Water_Access (X, Y)
               then
                  return;
               end if;
               T.Irrigation := True;
            when Build_Mine =>
               if Info.Mine_Bonus = 0 or else T.Mine
                 or else T.Terrain /= Hills
               then
                  return;
               end if;
               T.Mine := True;
               T.Irrigation := False;
            when Clean_Up =>
               if not T.Pollution then
                  return;
               end if;
               T.Pollution := False;
         end case;
         N := Tile_Yield (X, Y, P, No_City);
         T := Saved;
         V := 3 * (N.Food - Base.Food) + 2 * (N.Shields - Base.Shields)
           + 2 * (N.Trade - Base.Trade);
         if Ord = Clean_Up then
            V := V + 12;   --  pollution also warms the planet
         end if;
         V := V * 10 / Integer'Max (1, Work_Turns (T.Terrain, Ord));
         if V > Best then
            Best := V;
            O := Ord;
         end if;
      end Try;
   begin
      O := Build_Road;
      if T.Terrain = Ocean or else T.City /= No_City then
         return 0;
      end if;
      Base := Tile_Yield (X, Y, P, No_City);
      Try (Clean_Up);
      Try (Build_Irrigation);
      Try (Build_Mine);
      Try (Build_Road);
      Try (Build_Railroad);
      return Best;
   end Improvement_Value;

   procedure Auto_Work_Step (U : Unit_Id) is
      UR     : Unit_Rec renames G.Units (U);
      P      : constant Player_Index := UR.Owner;
      Best_X : Integer := -1;
      Best_Y : Integer := -1;
      Best_O : Work_Order := Build_Road;
      Best_S : Integer := 0;
      O      : Work_Order;
      V, S   : Integer;
      Taken  : Boolean;
      Res    : Path_Status;
   begin
      if UR.Order in Work_Order or else UR.Moves <= 0 then
         return;
      end if;
      Paths.Flood (U, 120);
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner = P then
            for I in 2 .. Num_Radius loop
               declare
                  X : constant Integer := City_Tile_X (C, I);
                  Y : constant Integer := City_Tile_Y (C, I);
               begin
                  if On_Map (Y)
                    and then Paths.Cost (X, Y) < Paths.Unreachable
                    and then (Tile_Owner (X, Y) = No_Player
                              or else Tile_Owner (X, Y) = P)
                  then
                     V := Improvement_Value (X, Y, P, O);
                     if V > 0 then
                        if G.Map (X, Y).Worked_By /= No_City then
                           V := V * 2;
                        end if;
                        --  someone else already on it?
                        Taken := False;
                        for W in Unit_Index loop
                           if W /= U and then G.Units (W).Alive
                             and then G.Units (W).Owner = P
                             and then G.Units (W).Kind = Settlers
                             and then ((G.Units (W).X = X
                                        and then G.Units (W).Y = Y
                                        and then G.Units (W).Order
                                                 in Work_Order)
                                       or else
                                       (G.Units (W).Target_X = X
                                        and then G.Units (W).Target_Y = Y
                                        and then (G.Units (W).Order
                                                    = Auto_Work
                                                  or else G.Units (W).Job
                                                    = Task_Work)))
                           then
                              Taken := True;
                              exit;
                           end if;
                        end loop;
                        if not Taken then
                           S := V * 30 / (30 + Paths.Cost (X, Y));
                           if S > Best_S then
                              Best_S := S;
                              Best_X := X;
                              Best_Y := Y;
                              Best_O := O;
                           end if;
                        end if;
                     end if;
                  end if;
               end;
            end loop;
         end if;
      end loop;
      if Best_X < 0 then
         return;
      end if;
      UR.Target_X := Best_X;
      UR.Target_Y := Best_Y;
      Res := Move_Towards (U, Best_X, Best_Y);
      if Res = Arrived and then G.Units (U).Alive then
         if UR.Moves = 0 then
            UR.Moves := 1;   --  allow starting work on arrival
         end if;
         declare
            Keep : constant Order_Kind := UR.Order;
         begin
            Start_Work (U, Best_O);
            if UR.Order not in Work_Order then
               UR.Order := Keep;
            elsif Keep = Auto_Work then
               --  remember to resume automation after the job
               UR.Job := Task_Work;
            end if;
         end;
      end if;
   end Auto_Work_Step;

   function Needs_Orders (U : Unit_Id) return Boolean is
      UR : Unit_Rec renames G.Units (U);
   begin
      return UR.Alive and then UR.Moves > 0 and then not UR.Done
        and then UR.Order = No_Order;
   end Needs_Orders;

   procedure Run_Orders (P : Player_Index) is
   begin
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Owner = P
           and then G.Units (U).Moves > 0
         then
            case G.Units (U).Order is
               when Go_To =>
                  Do_Goto (U);
               when Explore =>
                  for I in 1 .. 4 loop
                     exit when not G.Units (U).Alive
                       or else G.Units (U).Moves <= 0;
                     if not Explore_Step (U) then
                        if G.Units (U).Alive then
                           G.Units (U).Order := No_Order;
                           Message (P, Unit_Name (U)
                                    & ": nothing left to explore.");
                        end if;
                        exit;
                     end if;
                  end loop;
               when Auto_Work =>
                  Auto_Work_Step (U);
               when others =>
                  null;
            end case;
         end if;
      end loop;
   end Run_Orders;

   ------------------------------------------------------------------
   --  Turn processing
   ------------------------------------------------------------------
   procedure Begin_Turn (P : Player_Index) is
      PR : Player_Rec renames G.Players (P);
   begin
      if not PR.Alive then
         return;
      end if;

      if PR.Anarchy_Turns > 0 then
         PR.Anarchy_Turns := PR.Anarchy_Turns - 1;
         if PR.Anarchy_Turns = 0 then
            PR.Gov := PR.Target_Gov;
            Clamp_Rates (P);
            Message (P, "Your new government is "
                     & Img (Gov_Table (PR.Gov).Name) & ".");
            if P /= Human then
               Message (Human, "The " & Civ_Name (P) & " adopt "
                        & Img (Gov_Table (PR.Gov).Name) & ".");
            end if;
         end if;
      end if;

      --  aircraft must return to a city or carrier in time
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Owner = P
           and then Is_Air (U)
         then
            if At_Base (U) then
               G.Units (U).Fuel_Used := 0;
            else
               G.Units (U).Fuel_Used := G.Units (U).Fuel_Used + 1;
               if G.Units (U).Fuel_Used >= Unit_Table (G.Units (U).Kind).Fuel
               then
                  Message (P, "Your " & Unit_Name (U)
                           & " ran out of fuel and was lost.");
                  Kill_Unit (U);
               end if;
            end if;
         end if;
      end loop;

      --  units: healing, work, moves
      for U in Unit_Index loop
         declare
            UR : Unit_Rec renames G.Units (U);
         begin
            if UR.Alive and then UR.Owner = P then
               declare
                  Max : constant Integer := Max_HP (UR.Kind);
                  C   : constant City_Id := City_At (UR.X, UR.Y);
                  Heal : Integer := 0;
               begin
                  if UR.HP < Max
                    and then (UR.Moves >= Full_Moves (U)
                              or else UR.Order = Fortified
                              or else UR.Order = Sentry)
                  then
                     if C /= No_City then
                        if Has_Building (C, Barracks) then
                           Heal := Max;
                        else
                           Heal := Max / 3;
                        end if;
                     else
                        Heal := Integer'Max (1, Max / 10);
                     end if;
                     UR.HP := Integer'Min (Max, UR.HP + Heal);
                  end if;
               end;
               UR.Moves := Full_Moves (U);
               UR.Done := False;
               if UR.Order in Work_Order then
                  UR.Moves := 0;
                  UR.Work_Left := UR.Work_Left - 1;
                  if UR.Work_Left <= 0 then
                     Finish_Work (U);
                     if UR.Job = Task_Work and then P = Human then
                        UR.Order := Auto_Work;
                        UR.Job := Task_None;
                     end if;
                  end if;
               elsif UR.Order = Sentry and then Enemy_Adjacent (P, UR.X, UR.Y)
                 and then UR.Carried_By = No_Unit
               then
                  UR.Order := No_Order;
               end if;
            end if;
         end;
      end loop;

      --  cities
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner = P then
            Process_City (C);
         end if;
      end loop;

      --  research
      if PR.Researching /= No_Tech and then PR.Bulbs >= Tech_Cost (P) then
         PR.Bulbs := PR.Bulbs - Tech_Cost (P);
         Gain_Tech (P, PR.Researching);
         PR.Researching := No_Tech;
      elsif PR.Researching = No_Tech and then not Any_Research (P)
        and then PR.Bulbs >= Tech_Cost (P)
      then
         PR.Bulbs := PR.Bulbs - Tech_Cost (P);
         PR.Future_Techs := PR.Future_Techs + 1;
         Message (P, "Future Technology" & Integer'Image (PR.Future_Techs)
                  & " discovered!");
      end if;

      for Q in Player_Index loop
         PR.Relation_Age (Q) := PR.Relation_Age (Q) + 1;
         if PR.Relations (Q) = Ceasefire and then PR.Relation_Age (Q) >= 16
           and then Q > P
         then
            PR.Relations (Q) := War;
            G.Players (Q).Relations (P) := War;
            PR.Relation_Age (Q) := 0;
            G.Players (Q).Relation_Age (P) := 0;
            if P = Human or else Q = Human then
               Notify ("The ceasefire between the " & Civ_Name (P)
                       & " and the " & Civ_Name (Q)
                       & " has expired. You are at war again!");
            end if;
         end if;
         --  long peace slowly builds trust; war slowly erodes it
         if G.Turn mod 5 = 0 and then Q /= P then
            case PR.Relations (Q) is
               when Peace =>
                  --  aggressive rulers never fully trust their neighbours
                  if PR.Attitude (Q) < 30 - 10 * PR.Aggression then
                     Change_Attitude (P, Q, 1);
                  end if;
               when War =>
                  if PR.Attitude (Q) > -40 then
                     Change_Attitude (P, Q, -1);
                  end if;
               when others =>
                  null;
            end case;
         end if;
      end loop;
      Update_Visibility (P);
   end Begin_Turn;

   ------------------------------------------------------------------
   --  Diplomacy and score
   ------------------------------------------------------------------
   procedure Change_Attitude (P, Q : Player_Index; Delta_V : Integer) is
      A : Integer renames G.Players (P).Attitude (Q);
   begin
      if P /= Q then
         A := Integer'Max (-100, Integer'Min (100, A + Delta_V));
      end if;
   end Change_Attitude;

   procedure Declare_War (P, Q : Player_Index) is
      Broken : constant Boolean :=
        G.Players (P).Relations (Q) in Peace | Ceasefire;
   begin
      if P = Q then
         return;
      end if;
      if Q /= Barbarian then
         Stat_Wars := Stat_Wars + 1;
      end if;
      if Broken and then Q /= Barbarian then
         --  the victim is furious, everyone else trusts P less
         Change_Attitude (Q, P, -50);
         for O in 1 .. Last_Civ_Player loop
            if O /= P and then O /= Q then
               Change_Attitude (O, P, -15);
            end if;
         end loop;
      end if;
      G.Players (P).Relations (Q) := War;
      G.Players (Q).Relations (P) := War;
      G.Players (P).Relation_Age (Q) := 0;
      G.Players (Q).Relation_Age (P) := 0;
      if P = Human or else Q = Human then
         Sound.Play (Sound.War_Fx);
      end if;
      if P = Human then
         Message (Human, "You declare war on the " & Civ_Name (Q) & ".");
      elsif Q = Human then
         Notify ("The " & Civ_Name (P) & " declare war on you!");
      else
         Message (Human, "The " & Civ_Name (P) & " declare war on the "
                  & Civ_Name (Q) & ".");
      end if;
   end Declare_War;

   procedure Make_Ceasefire (P, Q : Player_Index) is
   begin
      if P = Q then
         return;
      end if;
      G.Players (P).Relations (Q) := Ceasefire;
      G.Players (Q).Relations (P) := Ceasefire;
      G.Players (P).Relation_Age (Q) := 0;
      G.Players (Q).Relation_Age (P) := 0;
      Change_Attitude (P, Q, 5);
      Change_Attitude (Q, P, 5);
      if P = Human or else Q = Human then
         Message (Human, "Ceasefire agreed between the " & Civ_Name (P)
                  & " and the " & Civ_Name (Q) & " (16 turns).");
      end if;
   end Make_Ceasefire;

   procedure Make_Peace (P, Q : Player_Index) is
   begin
      if P = Q then
         return;
      end if;
      Change_Attitude (P, Q, 10);
      Change_Attitude (Q, P, 10);
      G.Players (P).Relations (Q) := Peace;
      G.Players (Q).Relations (P) := Peace;
      G.Players (P).Relation_Age (Q) := 0;
      G.Players (Q).Relation_Age (P) := 0;
      if P = Human or else Q = Human then
         Message (Human, "Peace treaty signed between the "
                  & Civ_Name (P) & " and the " & Civ_Name (Q) & ".");
      else
         Message (Human, "The " & Civ_Name (P) & " and the " & Civ_Name (Q)
                  & " make peace.");
      end if;
   end Make_Peace;

   function Strength (P : Player_Index) return Natural is
      N : Natural := 0;
   begin
      for U in Unit_Index loop
         declare
            UR : Unit_Rec renames G.Units (U);
         begin
            if UR.Alive and then UR.Owner = P and then Is_Military (U) then
               N := N + (Unit_Table (UR.Kind).Attack
                         + Unit_Table (UR.Kind).Defense)
                 * Unit_Table (UR.Kind).HP / 10;
            end if;
         end;
      end loop;
      return N + 2 * City_Count (P);
   end Strength;

   function Score (P : Player_Index) return Natural is
      N : Natural := Total_Citizens (P) + 2 * Known_Count (P)
        + 5 * G.Players (P).Future_Techs;
   begin
      for W in Wonder_Kind loop
         if Owns_Wonder (P, W) then
            N := N + 20;
         end if;
      end loop;
      return N;
   end Score;

end Logic;
