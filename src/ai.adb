with World; use World;
with Rules; use Rules;
with Logic; use Logic;
with Paths;
with Rng;

package body AI is

   ------------------------------------------------------------------
   --  Helpers
   ------------------------------------------------------------------
   function At_War_Any (P : Player_Index) return Boolean is
   begin
      for Q in Player_Index loop
         if Is_Alive (Q) and then At_War (P, Q) then
            return True;
         end if;
      end loop;
      return False;
   end At_War_Any;

   function Enemy_Near (P : Player_Index; X, Y, R : Integer) return Natural is
      N : Natural := 0;
   begin
      for U in Unit_Index loop
         if G.Units (U).Alive and then At_War (P, G.Units (U).Owner)
           and then Is_Military (U)
           and then Dist (X, Y, G.Units (U).X, G.Units (U).Y) <= R
         then
            N := N + 1;
         end if;
      end loop;
      return N;
   end Enemy_Near;

   function Defenders_In (C : City_Id) return Natural is
      N   : Natural := 0;
      Cur : Unit_Id := G.Map (G.Cities (C).X, G.Cities (C).Y).Units;
   begin
      while Cur /= No_Unit loop
         if Is_Military (Cur) and then not Is_Ship (Cur) then
            N := N + 1;
         end if;
         Cur := G.Units (Cur).Next;
      end loop;
      return N;
   end Defenders_In;

   function Assigned_Defenders (C : City_Id) return Natural is
      N : Natural := 0;
   begin
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Owner = G.Cities (C).Owner
           and then G.Units (U).Job = Task_Defend
           and then G.Units (U).Target_X = G.Cities (C).X
           and then G.Units (U).Target_Y = G.Cities (C).Y
         then
            N := N + 1;
         end if;
      end loop;
      return N;
   end Assigned_Defenders;

   function Wanted_Defenders (C : City_Id) return Natural is
      CR : City_Rec renames G.Cities (C);
      W  : Natural := 1;
   begin
      if CR.Size >= 4 or else At_War_Any (CR.Owner) then
         W := 2;
      end if;
      if Enemy_Near (CR.Owner, CR.X, CR.Y, 4) > 0 then
         W := W + 1;
      end if;
      if CR.Size >= 8 then
         W := W + 1;
      end if;
      return W;
   end Wanted_Defenders;

   function Count_Job (P : Player_Index; J : AI_Task_Kind) return Natural is
      N : Natural := 0;
   begin
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Owner = P
           and then G.Units (U).Job = J
         then
            N := N + 1;
         end if;
      end loop;
      return N;
   end Count_Job;

   function Count_Kind (P : Player_Index; K : Unit_Kind) return Natural is
      N : Natural := 0;
   begin
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Owner = P
           and then G.Units (U).Kind = K
         then
            N := N + 1;
         end if;
      end loop;
      return N;
   end Count_Kind;

   function Building_Settlers (P : Player_Index) return Natural is
      N : Natural := 0;
   begin
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner = P
           and then G.Cities (C).Prod.Is_Unit
           and then G.Cities (C).Prod.Unit = Settlers
         then
            N := N + 1;
         end if;
      end loop;
      return N;
   end Building_Settlers;

   ------------------------------------------------------------------
   --  City sites
   ------------------------------------------------------------------
   function Site_Ok (P : Player_Index; X, Y : Integer) return Boolean is
      T : Tile_Rec renames G.Map (Wrap_X (X), Y);
   begin
      if T.Terrain in Ocean | Arctic | Mountains then
         return False;
      end if;
      if Y < 2 or else Y > Map_H - 3 then
         return False;
      end if;
      if Tile_Owner (X, Y) /= No_Player and then Tile_Owner (X, Y) /= P then
         return False;
      end if;
      for C in City_Index loop
         if G.Cities (C).Alive then
            declare
               D : constant Natural :=
                 Dist (X, Y, G.Cities (C).X, G.Cities (C).Y);
            begin
               if D < 4 then
                  return False;
               end if;
               if G.Cities (C).Owner /= P and then D < 6 then
                  return False;
               end if;
            end;
         end if;
      end loop;
      return True;
   end Site_Ok;

   function Site_Value (X, Y : Integer) return Integer is
      S     : Integer := 0;
      Y2    : Yield;
      Ocean_N : Natural := 0;
   begin
      for I in 1 .. Num_Radius loop
         declare
            TX : constant Integer := Wrap_X (X + City_Offsets (I).DX);
            TY : constant Integer := Y + City_Offsets (I).DY;
         begin
            if On_Map (TY) then
               Y2 := Tile_Yield (TX, TY, No_Player, No_City);
               if G.Map (TX, TY).Terrain = Ocean then
                  Ocean_N := Ocean_N + 1;
                  if Ocean_N <= 6 then
                     S := S + 3 + Y2.Food;
                  end if;
               else
                  S := S + Y2.Food * 3 + Y2.Shields * 2 + Y2.Trade;
               end if;
               if G.Map (TX, TY).Worked_By /= No_City then
                  S := S - 3;
               end if;
            end if;
         end;
      end loop;
      if G.Map (Wrap_X (X), Y).River then
         S := S + 6;
      end if;
      if Ocean_N > 0 then
         S := S + 4;
      end if;
      if G.Map (Wrap_X (X), Y).Terrain in Grassland | Plains | Hills then
         S := S + 4;
      end if;
      return S;
   end Site_Value;

   --  Find best site reachable by settler U.  Returns False if none.
   function Find_Site (U : Unit_Id; BX, BY : out Integer) return Boolean is
      P      : constant Player_Index := G.Units (U).Owner;
      Best   : Integer := 45;
      V      : Integer;
   begin
      BX := -1;
      BY := -1;
      Paths.Flood (U, 75);
      for X in 0 .. Map_W - 1 loop
         for Y in 0 .. Map_H - 1 loop
            if Paths.Cost (X, Y) < Paths.Unreachable
              and then Site_Ok (P, X, Y)
            then
               V := Site_Value (X, Y) - Paths.Cost (X, Y) / 2;
               if V > Best then
                  Best := V;
                  BX := X;
                  BY := Y;
               end if;
            end if;
         end loop;
      end loop;
      return BX >= 0;
   end Find_Site;

   function Sites_Available (P : Player_Index) return Boolean is
      Count : Natural := 0;
   begin
      --  rough check: any good site within 8 tiles of one of our cities
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner = P then
            for DY in -8 .. 8 loop
               for DX in -8 .. 8 loop
                  declare
                     X : constant Integer := Wrap_X (G.Cities (C).X + DX);
                     Y : constant Integer := G.Cities (C).Y + DY;
                  begin
                     if On_Map (Y)
                       and then G.Map (X, Y).Continent
                         = G.Map (G.Cities (C).X, G.Cities (C).Y).Continent
                       and then Site_Ok (P, X, Y)
                       and then Site_Value (X, Y) > 50
                     then
                        Count := Count + 1;
                        if Count >= 2 then
                           return True;
                        end if;
                     end if;
                  end;
               end loop;
            end loop;
         end if;
      end loop;
      return False;
   end Sites_Available;

   ------------------------------------------------------------------
   --  Research and government
   ------------------------------------------------------------------
   function Tech_Weight (P : Player_Index; T : Tech_Kind) return Integer is
      A : constant Integer := G.Players (P).Aggression;
   begin
      case T is
         when Bronze_Working | Ceremonial_Burial | Alphabet => return 20;
         when Code_Of_Laws | Monarchy => return 28;
         when Currency | Writing | Pottery => return 14;
         when Masonry => return 12;
         when Warrior_Code | Iron_Working | Horseback_Riding
            | The_Wheel => return 8 + 4 * A;
         when Feudalism | Mathematics => return 10 + 3 * A;
         when Gunpowder | Conscription => return 30;
         when Monotheism | Philosophy | Literacy => return 15;
         when The_Republic => return 14 - 4 * A;
         when Banking | University | Astronomy | Invention => return 13;
         when Chivalry | Metallurgy | Machine_Tools => return 10 + 4 * A;
         when Seafaring | Map_Making | Navigation => return 6;
         when others => return 10;
      end case;
   end Tech_Weight;

   procedure Choose_Research (P : Player_Index) is
      Best   : Tech_Kind := No_Tech;
      Best_V : Integer := Integer'First;
      V      : Integer;
   begin
      for T in Real_Tech loop
         if Can_Research (P, T) then
            V := Tech_Weight (P, T) + Rng.Range_Int (0, 12);
            if V > Best_V then
               Best_V := V;
               Best := T;
            end if;
         end if;
      end loop;
      G.Players (P).Researching := Best;
   end Choose_Research;

   procedure Manage_Government (P : Player_Index) is
      PR : Player_Rec renames G.Players (P);
   begin
      if PR.Gov = Anarchy then
         return;
      end if;
      if PR.Gov = Despotism and then Can_Use_Gov (P, Monarchy) then
         Start_Revolution (P, Monarchy);
      elsif PR.Gov in Despotism | Monarchy
        and then Can_Use_Gov (P, Republic)
        and then PR.Aggression = 0 and then not At_War_Any (P)
      then
         Start_Revolution (P, Republic);
      end if;
   end Manage_Government;

   procedure Manage_Taxes (P : Player_Index) is
      PR : Player_Rec renames G.Players (P);
      Inc : Integer;
   begin
      if PR.Gov = Anarchy then
         return;
      end if;
      PR.Lux := 0;
      PR.Tax := 3;
      Clamp_Rates (P);
      Inc := Gold_Income (P);
      if Inc < 0 or else PR.Gold < 40 then
         PR.Tax := PR.Tax + 2;
      elsif PR.Gold > 300 then
         PR.Tax := 2;
      end if;
      Clamp_Rates (P);
   end Manage_Taxes;

   ------------------------------------------------------------------
   --  Diplomacy
   ------------------------------------------------------------------
   function Close_To (P, Q : Player_Index; R : Natural) return Boolean is
   begin
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner = P then
            for D in City_Index loop
               if G.Cities (D).Alive and then G.Cities (D).Owner = Q
                 and then Dist (G.Cities (C).X, G.Cities (C).Y,
                                G.Cities (D).X, G.Cities (D).Y) <= R
                 and then G.Map (G.Cities (C).X, G.Cities (C).Y).Continent
                   = G.Map (G.Cities (D).X, G.Cities (D).Y).Continent
               then
                  return True;
               end if;
            end loop;
         end if;
      end loop;
      return False;
   end Close_To;

   function Accepts_Peace (P, Q : Player_Index) return Boolean is
      SP : constant Natural := Strength (P);
      SQ : constant Natural := Strength (Q);
   begin
      if G.Players (P).Relation_Age (Q) < 8 then
         return False;
      end if;
      if SP * 10 <= SQ * 12 then
         return True;
      end if;
      return Rng.Chance (15);
   end Accepts_Peace;

   function Attitude (P : Player_Index) return String is
      SP : constant Natural := Strength (P);
      SH : constant Natural := Strength (Human);
   begin
      if G.Players (P).Relations (Human) = War then
         return "hostile";
      elsif SP > SH * 3 / 2 and then G.Players (P).Aggression >= 1 then
         return "arrogant";
      elsif G.Players (P).Aggression = 0 then
         return "friendly";
      else
         return "wary";
      end if;
   end Attitude;

   procedure Diplomacy (P : Player_Index) is
      PR : Player_Rec renames G.Players (P);
   begin
      for Q in Player_Index loop
         if Q /= P and then Is_Alive (Q) then
            case PR.Relations (Q) is
               when Peace =>
                  if PR.Relation_Age (Q) > 20
                    and then Strength (P) * 10 > Strength (Q) * 14
                    and then Close_To (P, Q, 14)
                    and then Rng.Chance (2 + 2 * PR.Aggression
                                         + (if Q = Human
                                            then G.Difficulty else 0))
                  then
                     Declare_War (P, Q);
                  end if;
               when War =>
                  if PR.Relation_Age (Q) > 12
                    and then (Strength (P) * 10 < Strength (Q) * 8
                              or else Rng.Chance (4))
                  then
                     if Q = Human then
                        if Ask_Human /= null
                          and then Ask_Human
                            ("The " & Civ_Name (P)
                             & " propose a peace treaty. Accept?")
                        then
                           Make_Peace (P, Q);
                        else
                           PR.Relation_Age (Q) := 0;
                           G.Players (Q).Relation_Age (P) := 0;
                        end if;
                     elsif Accepts_Peace (P => Q, Q => P) then
                        Make_Peace (P, Q);
                     end if;
                  end if;
               when No_Contact =>
                  null;
            end case;
         end if;
      end loop;
   end Diplomacy;

   ------------------------------------------------------------------
   --  Production
   ------------------------------------------------------------------
   function Best_Defender_Kind (C : City_Id) return Unit_Kind is
      Best : Unit_Kind := Warriors;
      BV   : Integer := -1;
   begin
      for K in Unit_Kind loop
         if Unit_Table (K).Military and then not Unit_Table (K).Ship
           and then Can_Build_Unit (C, K)
         then
            declare
               V : constant Integer :=
                 Unit_Table (K).Defense * Unit_Table (K).HP * 10
                 - Unit_Table (K).Cost / 10;
            begin
               if V > BV then
                  BV := V;
                  Best := K;
               end if;
            end;
         end if;
      end loop;
      return Best;
   end Best_Defender_Kind;

   function Best_Attacker_Kind (C : City_Id) return Unit_Kind is
      Best : Unit_Kind := Warriors;
      BV   : Integer := -1;
   begin
      for K in Unit_Kind loop
         if Unit_Table (K).Military and then not Unit_Table (K).Ship
           and then Can_Build_Unit (C, K)
         then
            declare
               V : constant Integer :=
                 Unit_Table (K).Attack * Unit_Table (K).HP
                   * Unit_Table (K).FP * 4
                 + Unit_Table (K).Defense * 4 + Unit_Table (K).Moves * 6;
            begin
               if V > BV then
                  BV := V;
                  Best := K;
               end if;
            end;
         end if;
      end loop;
      return Best;
   end Best_Attacker_Kind;

   function Unit_Prod (K : Unit_Kind) return Production is
   begin
      return (Is_Unit => True, Unit => K, Building => Barracks);
   end Unit_Prod;

   function Bld_Prod (B : Building_Kind) return Production is
   begin
      return (Is_Unit => False, Unit => Warriors, Building => B);
   end Bld_Prod;

   function Choose_Production (C : City_Id) return Production is
      CR     : City_Rec renames G.Cities (C);
      P      : constant Player_Index := CR.Owner;
      PR     : Player_Rec renames G.Players (P);
      S      : constant City_Stats := Compute (C);
      Cities : constant Natural := City_Count (P);
      War    : constant Boolean := At_War_Any (P);
      Threat : constant Natural := Enemy_Near (P, CR.X, CR.Y, 4);
      Defs   : constant Natural := Defenders_In (C);
      Want   : constant Natural := Wanted_Defenders (C);
      In_Prod    : constant Natural :=
        Building_Settlers (P)
        - (if CR.Prod.Is_Unit and then CR.Prod.Unit = Settlers then 1 else 0);
      Settlers_N : constant Natural := Count_Job (P, Task_Settle) + In_Prod;
      Workers_N  : constant Natural := Count_Job (P, Task_Work) + In_Prod;
      Room       : constant Integer :=
        S.Free_Units + S.Shields / 3 - S.Supported;
      Attackers : constant Natural := Count_Job (P, Task_Attack);
      Ocean_Worked : Natural := 0;
   begin
      if Defs < Want and then (Defs = 0 or else Threat > 0
                               or else Defs + 1 < Want
                               or else Rng.Chance (50))
      then
         return Unit_Prod (Best_Defender_Kind (C));
      end if;

      --  expansion
      if CR.Size >= 2 and then Threat = 0
        and then Settlers_N < 1 + Cities / 3
        and then Cities < 16
        and then (Cities < 3 or else Rng.Chance (60))
        and then Sites_Available (P)
      then
         return Unit_Prod (Settlers);
      end if;

      --  palace if we lost our capital
      if Capital (P) = No_City and then Can_Build (C, Palace)
        and then CR.Size >= 3
      then
         return Bld_Prod (Palace);
      end if;

      --  wartime
      if War and then Threat > 0 and then Can_Build (C, City_Walls)
        and then CR.Size >= 3
      then
         return Bld_Prod (City_Walls);
      end if;
      if War and then Attackers < 2 * Cities + PR.Aggression * 2
        and then Room > 0
        and then Rng.Chance (55 + 10 * PR.Aggression)
      then
         return Unit_Prod (Best_Attacker_Kind (C));
      end if;

      --  terrain improvers
      if Workers_N < (Cities + 1) / 2 and then CR.Size >= 3
        and then Room > 0
      then
         return Unit_Prod (Settlers);
      end if;

      --  infrastructure
      if (S.Unhappy > 0 or else CR.Size >= 4) and then Can_Build (C, Temple)
      then
         return Bld_Prod (Temple);
      end if;
      if S.Trade >= 4 and then Can_Build (C, Library) then
         return Bld_Prod (Library);
      end if;
      if S.Trade >= 5 and then Can_Build (C, Marketplace) then
         return Bld_Prod (Marketplace);
      end if;
      if CR.Size >= 7 and then Can_Build (C, Aqueduct) then
         return Bld_Prod (Aqueduct);
      end if;
      for I in 2 .. Num_Radius loop
         if CR.Worked (I)
           and then G.Map (City_Tile_X (C, I), City_Tile_Y (C, I)).Terrain
                    = Ocean
         then
            Ocean_Worked := Ocean_Worked + 1;
         end if;
      end loop;
      if Ocean_Worked >= 3 and then Can_Build (C, Harbour) then
         return Bld_Prod (Harbour);
      end if;
      if S.Corruption >= 3 and then Can_Build (C, Courthouse) then
         return Bld_Prod (Courthouse);
      end if;
      if CR.Size >= 4 and then Can_Build (C, Granary) and then Rng.Chance (20)
      then
         return Bld_Prod (Granary);
      end if;
      if S.Unhappy >= 2 and then Can_Build (C, Colosseum) then
         return Bld_Prod (Colosseum);
      end if;
      if S.Unhappy >= 2 and then Can_Build (C, Cathedral) then
         return Bld_Prod (Cathedral);
      end if;

      --  wonders in productive cities
      if S.Shields >= 6 then
         for W in Wonder_Kind loop
            if Can_Build (C, W) then
               declare
                  Someone : Boolean := False;
               begin
                  for O in City_Index loop
                     if O /= C and then G.Cities (O).Alive
                       and then G.Cities (O).Owner = P
                       and then not G.Cities (O).Prod.Is_Unit
                       and then G.Cities (O).Prod.Building in Wonder_Kind
                     then
                        Someone := True;
                     end if;
                  end loop;
                  if not Someone or else
                    (not CR.Prod.Is_Unit and then CR.Prod.Building = W)
                  then
                     return Bld_Prod (W);
                  end if;
               end;
            end if;
         end loop;
      end if;

      if Can_Build (C, University_B) then
         return Bld_Prod (University_B);
      end if;
      if Can_Build (C, Bank) then
         return Bld_Prod (Bank);
      end if;
      if Can_Build (C, Barracks) and then PR.Aggression >= 2 then
         return Bld_Prod (Barracks);
      end if;

      if Attackers < Cities + PR.Aggression * 2 and then G.Turn > 40
        and then Room > 1
      then
         return Unit_Prod (Best_Attacker_Kind (C));
      end if;
      if Defs < Want + 1 and then Room > 1 then
         return Unit_Prod (Best_Defender_Kind (C));
      end if;
      if Can_Build (C, Library) then
         return Bld_Prod (Library);
      end if;
      if Can_Build (C, Marketplace) then
         return Bld_Prod (Marketplace);
      end if;
      if Can_Build (C, Temple) then
         return Bld_Prod (Temple);
      end if;
      if Can_Build (C, Harbour) then
         return Bld_Prod (Harbour);
      end if;
      for B in Building_Kind loop
         if B not in Wonder_Kind and then B /= Palace and then Can_Build (C, B)
         then
            return Bld_Prod (B);
         end if;
      end loop;
      for W in Wonder_Kind loop
         if Can_Build (C, W) then
            return Bld_Prod (W);
         end if;
      end loop;
      if Room > 0 then
         return Unit_Prod (Best_Attacker_Kind (C));
      end if;
      return Unit_Prod (Settlers);
   end Choose_Production;

   procedure Manage_Cities (P : Player_Index) is
      PR : Player_Rec renames G.Players (P);
   begin
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner = P then
            declare
               CR   : City_Rec renames G.Cities (C);
               Cost : constant Positive := Prod_Cost (C, CR.Prod);
            begin
               if CR.Needs_Choice
                 or else not Valid_Production (C, CR.Prod)
                 or else CR.Shields * 2 < Cost
               then
                  declare
                     New_P : constant Production := Choose_Production (C);
                  begin
                     --  don't abandon a wonder half way through
                     if CR.Prod.Is_Unit or else CR.Shields * 4 < Cost
                       or else not Valid_Production (C, CR.Prod)
                       or else CR.Needs_Choice
                     then
                        Set_Production (C, New_P);
                     end if;
                  end;
               end if;

               --  emergency buy of defenders
               if Defenders_In (C) = 0
                 and then Enemy_Near (P, CR.X, CR.Y, 3) > 0
               then
                  Set_Production (C, Unit_Prod (Best_Defender_Kind (C)));
                  if Buy_Cost (C) <= PR.Gold then
                     declare
                        Ok : constant Boolean := Buy (C);
                        pragma Unreferenced (Ok);
                     begin
                        null;
                     end;
                  end if;
               end if;
            end;
         end if;
      end loop;

      --  spend surplus gold
      if PR.Gold > 120 + 20 * City_Count (P) then
         declare
            Best   : City_Id := No_City;
            Best_C : Natural := Natural'Last;
         begin
            for C in City_Index loop
               if G.Cities (C).Alive and then G.Cities (C).Owner = P
                 and then not G.Cities (C).Bought
                 and then G.Cities (C).Shields > 0
               then
                  declare
                     BC : constant Natural := Buy_Cost (C);
                  begin
                     if BC > 0 and then BC < Best_C then
                        Best_C := BC;
                        Best := C;
                     end if;
                  end;
               end if;
            end loop;
            if Best /= No_City and then Best_C + 80 < PR.Gold then
               declare
                  Ok : constant Boolean := Buy (Best);
                  pragma Unreferenced (Ok);
               begin
                  null;
               end;
            end if;
         end;
      end if;
   end Manage_Cities;

   ------------------------------------------------------------------
   --  Units
   ------------------------------------------------------------------
   procedure Settler_AI (U : Unit_Id) is
      UR : Unit_Rec renames G.Units (U);
      P  : constant Player_Index := UR.Owner;
      BX, BY : Integer;
      S  : Path_Status;
   begin
      if UR.Order in Work_Order then
         return;
      end if;
      if City_Count (P) = 0 and then Can_Found (U) then
         Found_City (U);
         return;
      end if;
      if UR.Job = Task_Settle then
         if not Site_Ok (P, UR.Target_X, UR.Target_Y) then
            UR.Job := Task_None;
         end if;
      end if;
      if UR.Job = Task_None then
         declare
            Cities  : constant Natural := City_Count (P);
            Workers : constant Natural := Count_Job (P, Task_Work);
         begin
            if Cities >= 3 and then Workers < (Cities + 1) / 2 then
               UR.Job := Task_Work;
            elsif Cities < 18 and then Find_Site (U, BX, BY) then
               UR.Job := Task_Settle;
               UR.Target_X := BX;
               UR.Target_Y := BY;
            else
               UR.Job := Task_Work;
            end if;
         end;
      end if;
      if UR.Job = Task_Settle then
         S := Move_Towards (U, UR.Target_X, UR.Target_Y);
         if S = Arrived then
            if UR.Moves = 0 then
               return;   --  found next turn
            end if;
            if Can_Found (U) then
               Found_City (U);
            else
               UR.Job := Task_None;
            end if;
         elsif S = Stuck then
            UR.Job := Task_None;
            UR.Wait_Turns := UR.Wait_Turns + 1;
         end if;
      elsif UR.Job = Task_Work then
         Auto_Work_Step (U);
      end if;
   end Settler_AI;

   function Try_Attack_Adjacent (U : Unit_Id; Threshold : Float) return Boolean
   is
      UR : Unit_Rec renames G.Units (U);
      P  : constant Player_Index := UR.Owner;
      Best_D : Integer := 0;
      Best_V : Float := Threshold;
      R  : Move_Result;
      In_Own_City : constant Boolean := City_At (UR.X, UR.Y) /= No_City;
   begin
      if Unit_Table (UR.Kind).Attack = 0 or else UR.Moves <= 0 then
         return False;
      end if;
      if In_Own_City and then Defenders_In (City_At (UR.X, UR.Y)) <= 1 then
         return False;
      end if;
      for D in 1 .. 8 loop
         declare
            NX : constant Integer := Wrap_X (UR.X + Dir_DX (D));
            NY : constant Integer := UR.Y + Dir_DY (D);
         begin
            if On_Map (NY) and then At_War (P, Tile_Owner (NX, NY)) then
               if G.Map (NX, NY).Units = No_Unit then
                  --  undefended city: take it
                  if G.Map (NX, NY).City /= No_City
                    and then not Is_Ship (U)
                  then
                     R := Move (U, NX, NY);
                     return True;
                  end if;
               elsif Can_Attack_Tile (U, NX, NY) then
                  declare
                     Def : constant Unit_Id := Best_Defender (NX, NY, U);
                     V   : Float := Win_Chance (U, Def);
                  begin
                     if G.Map (NX, NY).City /= No_City then
                        V := V + 0.1;
                     end if;
                     if V > Best_V then
                        Best_V := V;
                        Best_D := D;
                     end if;
                  end;
               end if;
            end if;
         end;
      end loop;
      if Best_D /= 0 then
         R := Move (U, UR.X + Dir_DX (Best_D), UR.Y + Dir_DY (Best_D));
         return R in Attacked_Won | Attacked_Lost | Captured;
      end if;
      return False;
   end Try_Attack_Adjacent;

   procedure Assign_Job (U : Unit_Id) is
      UR : Unit_Rec renames G.Units (U);
      P  : constant Player_Index := UR.Owner;
      Best   : City_Id := No_City;
      Best_N : Integer := Integer'First;
   begin
      --  city most in need of defenders
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner = P
           and then G.Map (G.Cities (C).X, G.Cities (C).Y).Continent
             = G.Map (UR.X, UR.Y).Continent
         then
            declare
               Need : constant Integer :=
                 Integer (Wanted_Defenders (C))
                 - Integer (Assigned_Defenders (C));
               V : constant Integer :=
                 Need * 100 - Dist (UR.X, UR.Y, G.Cities (C).X, G.Cities (C).Y);
            begin
               if Need > 0 and then V > Best_N then
                  Best_N := V;
                  Best := C;
               end if;
            end;
         end if;
      end loop;
      if Best /= No_City
        and then (Unit_Table (UR.Kind).Defense >= Unit_Table (UR.Kind).Attack
                  or else Assigned_Defenders (Best) = 0)
      then
         UR.Job := Task_Defend;
         UR.Target_X := G.Cities (Best).X;
         UR.Target_Y := G.Cities (Best).Y;
         return;
      end if;
      if At_War_Any (P) or else
        (G.Turn > 60 and then Unit_Table (UR.Kind).Attack
                              > Unit_Table (UR.Kind).Defense)
      then
         UR.Job := Task_Attack;
         return;
      end if;
      if G.Turn < 80 and then Count_Job (P, Task_Explore) < 1 then
         UR.Job := Task_Explore;
         return;
      end if;
      --  garrison the nearest city
      Best := Nearest_City (P, UR.X, UR.Y);
      if Best /= No_City then
         UR.Job := Task_Defend;
         UR.Target_X := G.Cities (Best).X;
         UR.Target_Y := G.Cities (Best).Y;
      else
         UR.Job := Task_Explore;
      end if;
   end Assign_Job;

   function Find_Target_City (U : Unit_Id; TX, TY : out Integer)
     return Boolean
   is
      UR     : Unit_Rec renames G.Units (U);
      P      : constant Player_Index := UR.Owner;
      Best_V : Integer := Integer'Last;
      Cont   : constant Natural := G.Map (UR.X, UR.Y).Continent;
   begin
      TX := -1;
      TY := -1;
      for C in City_Index loop
         declare
            CR : City_Rec renames G.Cities (C);
         begin
            if CR.Alive and then At_War (P, CR.Owner)
              and then G.Map (CR.X, CR.Y).Continent = Cont
              and then Explored (P, CR.X, CR.Y)
            then
               declare
                  V : constant Integer :=
                    Dist (UR.X, UR.Y, CR.X, CR.Y) * 3
                    + Defenders_In (C) * 4
                    + (if Has_Building (C, City_Walls) then 6 else 0);
               begin
                  if V < Best_V then
                     Best_V := V;
                     TX := CR.X;
                     TY := CR.Y;
                  end if;
               end;
            end if;
         end;
      end loop;
      return TX >= 0;
   end Find_Target_City;

   procedure Military_AI (U : Unit_Id) is
      UR : Unit_Rec renames G.Units (U);
      P  : constant Player_Index := UR.Owner;
      S  : Path_Status;
      TX, TY : Integer;
      Guard : Natural := 0;
   begin
      loop
         Guard := Guard + 1;
         exit when Guard > 4 or else not G.Units (U).Alive
           or else G.Units (U).Moves <= 0;

         --  opportunistic attacks
         if Try_Attack_Adjacent
           (U, (if UR.Job = Task_Attack then 0.55 else 0.7))
         then
            null;
         else
            if UR.Job = Task_Defend then
               declare
                  C : constant City_Id := City_At (UR.Target_X, UR.Target_Y);
               begin
                  if C = No_City or else G.Cities (C).Owner /= P then
                     UR.Job := Task_None;
                  end if;
               end;
            end if;
            if UR.Job = Task_None then
               Assign_Job (U);
            end if;

            case UR.Job is
               when Task_Defend =>
                  S := Move_Towards (U, UR.Target_X, UR.Target_Y);
                  if S = Arrived then
                     Fortify (U);
                  elsif S = Stuck then
                     UR.Job := Task_None;
                     Fortify (U);
                  end if;
                  exit;
               when Task_Explore =>
                  if not Explore_Step (U) then
                     UR.Job := Task_None;
                     if UR.Kind = Explorer then
                        Disband (U);
                     end if;
                  end if;
               when Task_Attack =>
                  if not At_War_Any (P) then
                     --  peace time: sit in a city
                     declare
                        C : constant City_Id := Nearest_City (P, UR.X, UR.Y);
                     begin
                        if C /= No_City then
                           S := Move_Towards (U, G.Cities (C).X,
                                              G.Cities (C).Y);
                           if S /= Underway then
                              Fortify (U);
                           end if;
                        else
                           Fortify (U);
                        end if;
                     end;
                     exit;
                  elsif Find_Target_City (U, TX, TY) then
                     S := Move_Towards (U, TX, TY);
                     if S = Stuck then
                        --  next to the target, or blocked
                        if Dist (UR.X, UR.Y, TX, TY) = 1 then
                           UR.Wait_Turns := UR.Wait_Turns + 1;
                           if not Try_Attack_Adjacent
                             (U, (if UR.Wait_Turns > 4 then 0.3 else 0.5))
                           then
                              Fortify (U);
                           end if;
                        else
                           Fortify (U);
                        end if;
                        exit;
                     end if;
                  else
                     --  nothing reachable: hunt units near our cities
                     if not Explore_Step (U) then
                        UR.Job := Task_None;
                        Fortify (U);
                     end if;
                     exit;
                  end if;
               when others =>
                  Fortify (U);
                  exit;
            end case;
         end if;
      end loop;
   end Military_AI;

   ------------------------------------------------------------------
   procedure Play_Turn (P : Player_Index) is
      PR : Player_Rec renames G.Players (P);
   begin
      if not PR.Alive then
         return;
      end if;
      if PR.Researching = No_Tech then
         Choose_Research (P);
      end if;
      Manage_Government (P);
      Manage_Taxes (P);
      Diplomacy (P);
      Manage_Cities (P);

      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Owner = P
           and then G.Units (U).Moves > 0
         then
            --  fortified defenders wake up to fight
            if G.Units (U).Order = Fortified then
               G.Units (U).Order := No_Order;
            end if;
            if G.Units (U).Kind = Settlers then
               Settler_AI (U);
            elsif Is_Ship (U) then
               Fortify (U);
            elsif G.Units (U).Kind = Explorer then
               if not Explore_Step (U) then
                  Disband (U);
               end if;
            else
               Military_AI (U);
            end if;
         end if;
      end loop;
      Update_Visibility (P);
   end Play_Turn;

end AI;
