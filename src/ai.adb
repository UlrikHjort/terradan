-- ***************************************************************************
--                              Ada Empires - AI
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
         if Q /= Barbarian and then Is_Alive (Q) and then At_War (P, Q) then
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
         if Is_Military (Cur) and then not Is_Ship (Cur)
           and then not Is_Air (Cur)
         then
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

   --  A barbarian city on the same continent within R of one of ours?
   function Transport_Ships (P : Player_Index) return Natural;

   function Barbarians_Near (P : Player_Index; R : Natural) return Boolean is
      Ships : constant Boolean := Transport_Ships (P) > 0;
   begin
      for B in City_Index loop
         if G.Cities (B).Alive and then G.Cities (B).Owner = Barbarian then
            for C in City_Index loop
               if G.Cities (C).Alive and then G.Cities (C).Owner = P
                 and then (Ships
                           or else G.Map (G.Cities (C).X, G.Cities (C).Y)
                                     .Continent
                             = G.Map (G.Cities (B).X, G.Cities (B).Y)
                                 .Continent)
                 and then Dist (G.Cities (C).X, G.Cities (C).Y,
                                G.Cities (B).X, G.Cities (B).Y) <= R
               then
                  return True;
               end if;
            end loop;
         end if;
      end loop;
      return False;
   end Barbarians_Near;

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

   function Ocean_Ships (P : Player_Index) return Natural is
      N : Natural := 0;
   begin
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Owner = P
           and then Is_Ship (U) and then G.Units (U).Kind /= Trireme
         then
            N := N + 1;
         end if;
      end loop;
      return N;
   end Ocean_Ships;

   function Building_Ships (P : Player_Index) return Natural is
      N : Natural := 0;
   begin
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner = P
           and then G.Cities (C).Prod.Is_Unit
           and then G.Cities (C).Prod.Unit in Ship_Kind
         then
            N := N + 1;
         end if;
      end loop;
      return N;
   end Building_Ships;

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
         when Trade => return 16;
         when Industrialization | Electronics => return 18;
         when Computers | Rocketry => return 22;
         when Mass_Production | Recycling => return 15;
         when Flight | Advanced_Flight | Automobile => return 10 + 3 * A;
         when Space_Flight => return 40;
         when others => return 10;
      end case;
   end Tech_Weight;

   procedure Choose_Research (P : Player_Index) is
      Best   : Tech_Kind := No_Tech;
      Best_V : Integer := Integer'First;
      V      : Integer;
      Crowded : constant Boolean :=
        City_Count (P) > 0 and then not Sites_Available (P);
   begin
      for T in Real_Tech loop
         if Can_Research (P, T) then
            V := Tech_Weight (P, T) + Rng.Range_Int (0, 12);
            if Crowded and then T in Map_Making | Seafaring | Navigation
            then
               V := V + 25;
            end if;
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

   function Attitude_Word (P, Q : Player_Index) return String is
      A : constant Integer := G.Players (P).Attitude (Q);
   begin
      if A >= 60 then
         return "worshipful";
      elsif A >= 25 then
         return "friendly";
      elsif A >= 8 then
         return "cordial";
      elsif A > -10 then
         return "neutral";
      elsif A > -30 then
         return "wary";
      elsif A > -60 then
         return "hostile";
      else
         return "furious";
      end if;
   end Attitude_Word;

   function Attitude (P : Player_Index) return String is
   begin
      return Attitude_Word (P, Human);
   end Attitude;

   function Losing (P, Q : Player_Index) return Boolean is
   begin
      return Strength (P) * 10 < Strength (Q) * 8;
   end Losing;

   function Accepts_Peace (P, Q : Player_Index) return Boolean is
      A : constant Integer := G.Players (P).Attitude (Q);
   begin
      if G.Players (P).Relations (Q) = War
        and then G.Players (P).Relation_Age (Q) < 8
      then
         return False;
      end if;
      if A < -50 then
         return False;
      end if;
      return Losing (P, Q) or else A >= 0
        or else (G.Players (P).Relations (Q) = Ceasefire and then A > -25)
        or else Rng.Chance (15);
   end Accepts_Peace;

   function Accepts_Ceasefire (P, Q : Player_Index) return Boolean is
      A : constant Integer := G.Players (P).Attitude (Q);
   begin
      if G.Players (P).Relation_Age (Q) < 4 or else A < -75 then
         return False;
      end if;
      return Losing (P, Q) or else A > -30 or else Rng.Chance (30);
   end Accepts_Ceasefire;

   function Accepts_Trade (P, Q : Player_Index; Give, Get : Tech_Kind)
     return Boolean
   is
      A : constant Integer := G.Players (P).Attitude (Q);
   begin
      if At_War (P, Q) or else A < -20
        or else not Has_Tech (P, Give) or else Has_Tech (P, Get)
        or else not Has_Tech (Q, Get) or else Has_Tech (Q, Give)
      then
         return False;
      end if;
      --  wary of arming a much stronger neighbour
      return Tech_Weight (P, Get) + A / 5 + 4
        >= Tech_Weight (Q, Give)
           + (if Strength (Q) > 2 * Strength (P) then 8 else 0);
   end Accepts_Trade;

   procedure Transfer_Tech (From, To : Player_Index; T : Tech_Kind) is
      pragma Unreferenced (From);
   begin
      if T /= No_Tech and then not Has_Tech (To, T) then
         Gain_Tech (To, T);
      end if;
   end Transfer_Tech;

   function Pays_Tribute (P, Q : Player_Index; Gold : Natural;
                          Tech : Tech_Kind) return Boolean
   is
      Pays : Boolean;
   begin
      if At_War (P, Q) then
         return False;
      end if;
      if Tech /= No_Tech then
         if not Has_Tech (P, Tech) or else Has_Tech (Q, Tech) then
            return False;
         end if;
      elsif Gold > G.Players (P).Gold then
         return False;
      end if;
      Pays := Strength (Q) >= 2 * Strength (P) + 4
        and then Close_To (P, Q, 16) and then Rng.Chance (75);
      if Pays then
         if Tech /= No_Tech then
            Transfer_Tech (P, Q, Tech);
         else
            G.Players (P).Gold := G.Players (P).Gold - Gold;
            G.Players (Q).Gold := G.Players (Q).Gold + Gold;
         end if;
         Change_Attitude (P, Q, -10);
      else
         Change_Attitude (P, Q, -12);
      end if;
      return Pays;
   end Pays_Tribute;

   procedure Receive_Gift (P, From : Player_Index; Gold : Natural;
                           Tech : Tech_Kind) is
   begin
      if Tech /= No_Tech and then not Has_Tech (P, Tech)
        and then Has_Tech (From, Tech)
      then
         Transfer_Tech (From, P, Tech);
         Change_Attitude (P, From, 8 + Tech_Weight (P, Tech) / 4);
      end if;
      if Gold > 0 and then Gold <= G.Players (From).Gold then
         G.Players (From).Gold := G.Players (From).Gold - Gold;
         G.Players (P).Gold := G.Players (P).Gold + Gold;
         Change_Attitude (P, From, Natural'Min (25, 2 + Gold / 8));
      end if;
   end Receive_Gift;

   --  A technology From knows that To could research right now.
   function Tradeable (From, To : Player_Index) return Tech_Kind is
      Best   : Tech_Kind := No_Tech;
      Best_V : Integer := Integer'First;
   begin
      for T in Real_Tech loop
         if Has_Tech (From, T) and then Can_Research (To, T)
           and then Tech_Weight (To, T) > Best_V
         then
            Best_V := Tech_Weight (To, T);
            Best := T;
         end if;
      end loop;
      return Best;
   end Tradeable;

   procedure Diplomacy (P : Player_Index) is
      PR : Player_Rec renames G.Players (P);
   begin
      for Q in Player_Index loop
         if Q /= P and then Q /= Barbarian and then Is_Alive (Q)
           and then PR.Relations (Q) /= No_Contact
         then
            declare
               A     : constant Integer := PR.Attitude (Q);
               Quiet : constant Boolean :=
                 G.Turn < PR.Last_Contact (Q) + 12;
            begin
               case PR.Relations (Q) is
                  when Peace =>
                     if PR.Relation_Age (Q) > 20
                       and then A < 15 + 10 * PR.Aggression
                       and then Strength (P) * 10 > Strength (Q) * 14
                       and then Close_To (P, Q, 14)
                       and then Rng.Chance
                         (Integer'Max (0, 2 + 2 * PR.Aggression - A / 10
                          + (if Q = Human then G.Difficulty else 0)))
                     then
                        Declare_War (P, Q);
                     elsif Q = Human and then not Quiet
                       and then Ask_Human /= null
                     then
                        --  bully the human, or offer a deal
                        declare
                           Want : constant Natural :=
                             10 * Natural'Min (G.Players (Q).Gold / 30,
                                               5 + G.Turn / 40);
                           Mine : constant Tech_Kind := Tradeable (P, Q);
                           His  : constant Tech_Kind := Tradeable (Q, P);
                        begin
                           if PR.Aggression >= 1 and then A < 20
                             and then Want >= 30
                             and then Strength (P) > 2 * Strength (Q)
                             and then Close_To (P, Q, 16)
                             and then Rng.Chance (25)
                           then
                              PR.Last_Contact (Q) := G.Turn;
                              if Ask_Human
                                ("The " & Civ_Name (P) & " ("
                                 & Attitude_Word (P, Q) & ") demand a tribute"
                                 & " of" & Natural'Image (Want)
                                 & " gold. Pay?")
                              then
                                 G.Players (Q).Gold :=
                                   G.Players (Q).Gold - Want;
                                 PR.Gold := PR.Gold + Want;
                                 Change_Attitude (P, Q, 8);
                              else
                                 Change_Attitude (P, Q, -15);
                                 if Rng.Chance (40 + 10 * PR.Aggression) then
                                    Declare_War (P, Q);
                                 end if;
                              end if;
                           elsif A >= 0 and then Mine /= No_Tech
                             and then His /= No_Tech
                             and then Rng.Chance (20)
                           then
                              PR.Last_Contact (Q) := G.Turn;
                              if Ask_Human
                                ("The " & Civ_Name (P) & " offer to teach you "
                                 & Img (Tech_Table (Mine).Name)
                                 & " in exchange for "
                                 & Img (Tech_Table (His).Name) & ". Accept?")
                              then
                                 Transfer_Tech (P, Q, Mine);
                                 Transfer_Tech (Q, P, His);
                                 Change_Attitude (P, Q, 6);
                              else
                                 Change_Attitude (P, Q, -2);
                              end if;
                           end if;
                        end;
                     elsif Q /= Human and then Q > P and then A >= 25
                       and then G.Players (Q).Attitude (P) >= 25
                       and then Rng.Chance (2)
                     then
                        --  friendly computer players swap knowledge
                        declare
                           Mine : constant Tech_Kind := Tradeable (P, Q);
                           His  : constant Tech_Kind := Tradeable (Q, P);
                        begin
                           if Mine /= No_Tech and then His /= No_Tech then
                              Transfer_Tech (P, Q, Mine);
                              Transfer_Tech (Q, P, His);
                              Change_Attitude (P, Q, 3);
                              Change_Attitude (Q, P, 3);
                           end if;
                        end;
                     end if;
                  when Ceasefire =>
                     if PR.Relation_Age (Q) > 5 and then A > -30
                       and then not Quiet and then Rng.Chance (35)
                     then
                        PR.Last_Contact (Q) := G.Turn;
                        if Q = Human then
                           if Ask_Human /= null
                             and then Ask_Human
                               ("The " & Civ_Name (P)
                                & " propose turning the ceasefire into a"
                                & " lasting peace. Accept?")
                           then
                              Make_Peace (P, Q);
                           end if;
                        elsif Accepts_Peace (P => Q, Q => P) then
                           Make_Peace (P, Q);
                        end if;
                     end if;
                  when War =>
                     if PR.Relation_Age (Q) > 12 and then not Quiet
                       and then (Losing (P, Q) or else Rng.Chance (4))
                       and then A > -70
                     then
                        PR.Last_Contact (Q) := G.Turn;
                        if Q = Human then
                           if Ask_Human /= null
                             and then Ask_Human
                               ("The " & Civ_Name (P)
                                & " (" & Attitude_Word (P, Q)
                                & ") propose a ceasefire. Accept?")
                           then
                              Make_Ceasefire (P, Q);
                           else
                              PR.Relation_Age (Q) := 0;
                              G.Players (Q).Relation_Age (P) := 0;
                           end if;
                        elsif Accepts_Ceasefire (P => Q, Q => P) then
                           Make_Ceasefire (P, Q);
                        end if;
                     end if;
                  when No_Contact =>
                     null;
               end case;
            end;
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
           and then not Unit_Table (K).Air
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
           and then not Unit_Table (K).Air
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

   function Overseas_Sites_Known (P : Player_Index) return Boolean;
   function Waiting_Sea (P : Player_Index) return Natural;
   function Best_Transport_Kind (C : City_Id; K : out Unit_Kind)
     return Boolean;

   Overseas_Cache_Turn : array (Player_Index) of Integer := (others => -1);
   Overseas_Cache      : array (Player_Index) of Boolean := (others => False);

   function Overseas_Known_Cached (P : Player_Index) return Boolean is
   begin
      if Overseas_Cache_Turn (P) /= G.Turn then
         Overseas_Cache_Turn (P) := G.Turn;
         Overseas_Cache (P) := Overseas_Sites_Known (P);
      end if;
      return Overseas_Cache (P);
   end Overseas_Known_Cached;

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

      --  sea transport and exploration
      declare
         K : Unit_Kind;
         Own_Ship : constant Natural :=
           (if CR.Prod.Is_Unit and then CR.Prod.Unit in Ship_Kind
            then 1 else 0);
      begin
         if Is_Coastal (CR.X, CR.Y) and then Best_Transport_Kind (C, K) then
            if Waiting_Sea (P) > 0
              and then Transport_Ships (P) < 1 + Waiting_Sea (P) / 4
              and then Building_Ships (P) - Own_Ship = 0
            then
               return Unit_Prod (K);
            end if;
            if Building_Ships (P) - Own_Ship = 0 and then G.Turn > 25
              and then
                ((Transport_Ships (P) = 0
                  and then (not Sites_Available (P) or else Rng.Chance (15)))
                 or else (K /= Trireme and then Ocean_Ships (P) = 0
                          and then Rng.Chance (25)))
            then
               return Unit_Prod (K);
            end if;
         end if;
      end;

      --  expansion
      if CR.Size >= 2 and then Threat = 0
        and then Settlers_N < 1 + Cities / 3
        and then Cities < 16
        and then (Cities < 3 or else Rng.Chance (60))
        and then (Sites_Available (P)
                  or else (Transport_Ships (P) > 0
                           and then Settlers_N < 2
                           and then Overseas_Known_Cached (P)))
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
      if not War and then Attackers < 3 and then Room > 0
        and then Barbarians_Near (P, 12)
      then
         return Unit_Prod (Best_Attacker_Kind (C));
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

      --  the race for space
      if Can_Build (C, Space_Colony) and then S.Shields >= 8 then
         declare
            Someone : Boolean := False;
         begin
            for O in City_Index loop
               if O /= C and then G.Cities (O).Alive
                 and then G.Cities (O).Owner = P
                 and then not G.Cities (O).Prod.Is_Unit
                 and then G.Cities (O).Prod.Building = Space_Colony
               then
                  Someone := True;
               end if;
            end loop;
            if not Someone then
               return Bld_Prod (Space_Colony);
            end if;
         end;
      end if;
      if Can_Build (C, Factory) and then S.Shields >= 8 then
         return Bld_Prod (Factory);
      end if;

      --  the modern age: pollution control, power, missile defence
      declare
         Smog : constant Natural := Pollution_Chance (C);
      begin
         if Smog >= 6 then
            if Can_Build (C, Mass_Transit) and then CR.Size >= 8 then
               return Bld_Prod (Mass_Transit);
            end if;
            if Can_Build (C, Recycling_Center) then
               return Bld_Prod (Recycling_Center);
            end if;
            if Can_Build (C, Mass_Transit) then
               return Bld_Prod (Mass_Transit);
            end if;
         end if;
         if Can_Build (C, Power_Plant) and then S.Shields >= 15
           and then Smog < 10
         then
            return Bld_Prod (Power_Plant);
         end if;
      end;
      if G.Wonders (Manhattan_Project) /= No_City
        and then Can_Build (C, SDI_Defense) and then CR.Size >= 8
        and then (War or else Rng.Chance (30))
      then
         return Bld_Prod (SDI_Defense);
      end if;
      if War and then Room > 0 then
         if Can_Build_Unit (C, Nuclear) and then PR.Aggression >= 2
           and then Count_Kind (P, Nuclear) = 0 and then S.Shields >= 10
           and then Rng.Chance (10)
         then
            return Unit_Prod (Nuclear);
         end if;
         if Can_Build_Unit (C, Bomber)
           and then Count_Kind (P, Bomber) < 1 + Cities / 4
           and then Rng.Chance (20)
         then
            return Unit_Prod (Bomber);
         end if;
         if Can_Build_Unit (C, Fighter)
           and then Count_Kind (P, Fighter) < 1 + Cities / 5
           and then Rng.Chance (12)
         then
            return Unit_Prod (Fighter);
         end if;
         if Can_Build_Unit (C, Battleship)
           and then Count_Kind (P, Battleship) < 1 + Cities / 6
           and then Rng.Chance (8)
         then
            return Unit_Prod (Battleship);
         end if;
      end if;

      --  a few diplomats for embassies and espionage
      declare
         K : constant Unit_Kind :=
           (if Can_Build_Unit (C, Spy) then Spy else Diplomat);
      begin
         if Can_Build_Unit (C, K)
           and then Count_Kind (P, Diplomat) + Count_Kind (P, Spy)
             < 1 + Cities / 6
           and then Rng.Chance (8)
         then
            for Q in 1 .. Last_Civ_Player loop
               if Q /= P and then Is_Alive (Q)
                 and then PR.Relations (Q) /= No_Contact
                 and then (not PR.Embassy (Q) or else At_War (P, Q))
               then
                  return Unit_Prod (K);
               end if;
            end loop;
         end if;
      end;

      --  caravans: help a wonder elsewhere, or open trade routes
      if Can_Build_Unit (C, Caravan) and then not War
        and then Count_Kind (P, Caravan) < 1 + Cities / 3
        and then (CR.Prod.Is_Unit or else CR.Prod.Building not in Wonder_Kind)
      then
         declare
            Wonder_Elsewhere : Boolean := False;
         begin
            for O in City_Index loop
               if O /= C and then G.Cities (O).Alive
                 and then G.Cities (O).Owner = P
                 and then not G.Cities (O).Prod.Is_Unit
                 and then G.Cities (O).Prod.Building in Wonder_Kind
                 and then G.Cities (O).Prod.Building /= Space_Colony
               then
                  Wonder_Elsewhere := True;
               end if;
            end loop;
            if (Wonder_Elsewhere and then Rng.Chance (35))
              or else (Logic.Route_Count (C) < Max_Routes
                       and then Rng.Chance (12))
            then
               return Unit_Prod (Caravan);
            end if;
         end;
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

      --  modernise obsolete units sitting in cities
      if PR.Gold > 80 then
         for U in Unit_Index loop
            if G.Units (U).Alive and then G.Units (U).Owner = P
              and then Can_Upgrade (U)
              and then PR.Gold - Upgrade_Cost (U) >= 50
            then
               Upgrade (U);
            end if;
         end loop;
      end if;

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
   function Sea_Travel (U : Unit_Id) return Boolean;
   function Find_Overseas_Site (U : Unit_Id; BX, BY : out Integer)
     return Boolean;
   function Can_Ferry (P : Player_Index) return Boolean;

   procedure Settler_AI (U : Unit_Id) is
      UR : Unit_Rec renames G.Units (U);
      P  : constant Player_Index := UR.Owner;
      BX, BY : Integer;
      S  : Path_Status;
   begin
      if UR.Order in Work_Order or else UR.Carried_By /= No_Unit then
         return;
      end if;
      if UR.Sea_Target and then Sea_Travel (U) then
         return;
      end if;
      if City_Count (P) = 0 and then Can_Found (U) then
         Found_City (U);
         return;
      end if;
      if UR.Job = Task_Settle then
         if not Site_Ok (P, UR.Target_X, UR.Target_Y) then
            UR.Job := Task_None;
            UR.Sea_Target := False;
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
            elsif Cities < 18 and then Can_Ferry (P)
              and then Find_Overseas_Site (U, BX, BY)
            then
               UR.Job := Task_Settle;
               UR.Target_X := BX;
               UR.Target_Y := BY;
               UR.Sea_Target := True;
               UR.Wait_Turns := 0;
               return;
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

   ------------------------------------------------------------------
   --  Sea transport
   ------------------------------------------------------------------
   function Continent_Of (X, Y : Integer) return Natural is
   begin
      if not On_Map (Y) then
         return 0;
      end if;
      return G.Map (Wrap_X (X), Y).Continent;
   end Continent_Of;

   function Port_For (U : Unit_Id) return City_Id is
      UR     : Unit_Rec renames G.Units (U);
      Cont   : constant Natural := Continent_Of (UR.X, UR.Y);
      Best   : City_Id := No_City;
      Best_D : Natural := Natural'Last;
   begin
      for C in City_Index loop
         declare
            CR : City_Rec renames G.Cities (C);
         begin
            if CR.Alive and then CR.Owner = UR.Owner
              and then Continent_Of (CR.X, CR.Y) = Cont
              and then Is_Coastal (CR.X, CR.Y)
              and then Dist (UR.X, UR.Y, CR.X, CR.Y) < Best_D
            then
               Best_D := Dist (UR.X, UR.Y, CR.X, CR.Y);
               Best := C;
            end if;
         end;
      end loop;
      return Best;
   end Port_For;

   function Transport_Ships (P : Player_Index) return Natural is
      N : Natural := 0;
   begin
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Owner = P
           and then Is_Land_Transport (G.Units (U).Kind)
         then
            N := N + 1;
         end if;
      end loop;
      return N;
   end Transport_Ships;

   function Waiting_Sea (P : Player_Index) return Natural is
      N : Natural := 0;
   begin
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Owner = P
           and then G.Units (U).Sea_Target
           and then G.Units (U).Carried_By = No_Unit
         then
            N := N + 1;
         end if;
      end loop;
      return N;
   end Waiting_Sea;

   function Best_Transport_Kind (C : City_Id; K : out Unit_Kind)
     return Boolean
   is
      Found : Boolean := False;
   begin
      K := Trireme;
      for S in Ship_Kind loop
         if Is_Land_Transport (S) and then Can_Build_Unit (C, S)
           and then (not Found
                     or else Unit_Table (S).Capacity
                       + Unit_Table (S).Moves
                       > Unit_Table (K).Capacity + Unit_Table (K).Moves)
         then
            K := S;
            Found := True;
         end if;
      end loop;
      return Found;
   end Best_Transport_Kind;

   --  Can P ship units overseas (has a transport or could build one)?
   function Can_Ferry (P : Player_Index) return Boolean is
      K : Unit_Kind;
   begin
      if Transport_Ships (P) > 0 then
         return True;
      end if;
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner = P
           and then Best_Transport_Kind (C, K)
         then
            return True;
         end if;
      end loop;
      return False;
   end Can_Ferry;

   function Adjacent_To_Continent (X, Y : Integer; Cont : Natural)
     return Boolean is
   begin
      for D in 1 .. 8 loop
         if Continent_Of (X + Dir_DX (D), Y + Dir_DY (D)) = Cont then
            return True;
         end if;
      end loop;
      return False;
   end Adjacent_To_Continent;

   --  Land units next to Ship step ashore on continent Cont, as close as
   --  possible to their own target.  Returns number landed.
   function Unload (Ship : Unit_Id; Cont : Natural) return Natural is
      SX : constant Integer := G.Units (Ship).X;
      SY : constant Integer := G.Units (Ship).Y;
      P  : constant Player_Index := G.Units (Ship).Owner;
      Cargo : array (1 .. 8) of Unit_Id := (others => No_Unit);
      N  : Natural := 0;
      Landed : Natural := 0;
      Cur : Unit_Id := G.Map (SX, SY).Units;
   begin
      while Cur /= No_Unit loop
         if G.Units (Cur).Carried_By = Ship and then N < Cargo'Last then
            N := N + 1;
            Cargo (N) := Cur;
         end if;
         Cur := G.Units (Cur).Next;
      end loop;
      for I in 1 .. N loop
         declare
            C      : constant Unit_Id := Cargo (I);
            Best   : Integer := 0;
            Best_D : Natural := Natural'Last;
            R      : Move_Result;
         begin
            for D in 1 .. 8 loop
               declare
                  NX : constant Integer := Wrap_X (SX + Dir_DX (D));
                  NY : constant Integer := SY + Dir_DY (D);
               begin
                  if Continent_Of (NX, NY) = Cont
                    and then (Tile_Owner (NX, NY) = No_Player
                              or else Tile_Owner (NX, NY) = P)
                    and then Dist (NX, NY, G.Units (C).Target_X,
                                   G.Units (C).Target_Y) < Best_D
                  then
                     Best_D := Dist (NX, NY, G.Units (C).Target_X,
                                     G.Units (C).Target_Y);
                     Best := D;
                  end if;
               end;
            end loop;
            if Best /= 0 and then G.Units (C).Moves > 0 then
               G.Units (C).Order := No_Order;
               R := Move (C, SX + Dir_DX (Best), SY + Dir_DY (Best));
               if R = Moved and then G.Units (C).Alive then
                  G.Units (C).Sea_Target := False;
                  G.Units (C).Wait_Turns := 0;
                  Landed := Landed + 1;
               end if;
            end if;
         end;
      end loop;
      return Landed;
   end Unload;

   procedure Sail_And_Land (Ship : Unit_Id) is
      SR     : Unit_Rec renames G.Units (Ship);
      First  : Unit_Id := No_Unit;
      Cur    : Unit_Id := G.Map (SR.X, SR.Y).Units;
      TX, TY : Integer;
      Cont   : Natural;
      Best_V : Integer := Integer'Last;
      LX, LY : Integer := -1;
      S      : Path_Status;
      N      : Natural;
      pragma Unreferenced (S, N);
   begin
      while Cur /= No_Unit loop
         if G.Units (Cur).Carried_By = Ship then
            First := Cur;
            exit;
         end if;
         Cur := G.Units (Cur).Next;
      end loop;
      if First = No_Unit then
         return;
      end if;
      TX := G.Units (First).Target_X;
      TY := G.Units (First).Target_Y;
      Cont := Continent_Of (TX, TY);
      if Cont = 0 then
         return;
      end if;
      if G.Map (SR.X, SR.Y).Terrain = Ocean
        and then Adjacent_To_Continent (SR.X, SR.Y, Cont)
      then
         N := Unload (Ship, Cont);
         return;
      end if;
      Paths.Flood (Ship, 3000);
      for X in 0 .. Map_W - 1 loop
         for Y in 0 .. Map_H - 1 loop
            if Paths.Cost (X, Y) < Paths.Unreachable
              and then G.Map (X, Y).Terrain = Ocean
              and then G.Map (X, Y).Units = No_Unit
              and then Adjacent_To_Continent (X, Y, Cont)
            then
               declare
                  V : constant Integer :=
                    Paths.Cost (X, Y) + 6 * Dist (X, Y, TX, TY);
               begin
                  if V < Best_V then
                     Best_V := V;
                     LX := X;
                     LY := Y;
                  end if;
               end;
            end if;
         end loop;
      end loop;
      if LX < 0 then
         SR.Wait_Turns := SR.Wait_Turns + 1;
         return;
      end if;
      S := Move_Towards (Ship, LX, LY);
      if G.Units (Ship).Alive and then G.Map (SR.X, SR.Y).Terrain = Ocean
        and then Adjacent_To_Continent (SR.X, SR.Y, Cont)
      then
         N := Unload (Ship, Cont);
      end if;
   end Sail_And_Land;

   --  Overseas site for a settler; only explored land on other continents.
   function Find_Overseas_Site (U : Unit_Id; BX, BY : out Integer)
     return Boolean
   is
      UR   : Unit_Rec renames G.Units (U);
      P    : constant Player_Index := UR.Owner;
      Home : constant Natural := Continent_Of (UR.X, UR.Y);
      Best : Integer := 55;
      V    : Integer;
   begin
      BX := -1;
      BY := -1;
      for X in 0 .. Map_W - 1 loop
         for Y in 0 .. Map_H - 1 loop
            if G.Map (X, Y).Terrain /= Ocean
              and then G.Map (X, Y).Continent /= Home
              and then Explored (P, X, Y)
              and then Site_Ok (P, X, Y)
            then
               V := Site_Value (X, Y) - Dist (UR.X, UR.Y, X, Y);
               if V > Best then
                  Best := V;
                  BX := X;
                  BY := Y;
               end if;
            end if;
         end loop;
      end loop;
      return BX >= 0;
   end Find_Overseas_Site;

   function Overseas_Sites_Known (P : Player_Index) return Boolean is
   begin
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner = P then
            declare
               Home : constant Natural :=
                 Continent_Of (G.Cities (C).X, G.Cities (C).Y);
            begin
               for X in 0 .. Map_W - 1 loop
                  for Y in 0 .. Map_H - 1 loop
                     if G.Map (X, Y).Terrain /= Ocean
                       and then G.Map (X, Y).Continent /= Home
                       and then Explored (P, X, Y)
                       and then Site_Ok (P, X, Y)
                       and then Site_Value (X, Y) > 55
                     then
                        return True;
                     end if;
                  end loop;
               end loop;
               return False;   --  only check from the first city
            end;
         end if;
      end loop;
      return False;
   end Overseas_Sites_Known;

   --  A land unit heading overseas: walk to the port and board a ship.
   --  Returns False when the unit has arrived and should act normally.
   function Sea_Travel (U : Unit_Id) return Boolean is
      UR   : Unit_Rec renames G.Units (U);
      Port : City_Id;
      S    : Path_Status;
      Ship : Unit_Id;
   begin
      if UR.Carried_By /= No_Unit then
         return True;    --  the ship is in charge
      end if;
      if Continent_Of (UR.X, UR.Y) = Continent_Of (UR.Target_X, UR.Target_Y)
      then
         UR.Sea_Target := False;
         return False;
      end if;
      Port := Port_For (U);
      if Port = No_City then
         UR.Sea_Target := False;
         UR.Job := Task_None;
         return True;
      end if;
      if UR.X = G.Cities (Port).X and then UR.Y = G.Cities (Port).Y then
         Ship := Free_Ship_At (UR.Owner, UR.X, UR.Y);
         if Ship /= No_Unit then
            UR.Carried_By := Ship;
            UR.Order := Sentry;
         else
            UR.Wait_Turns := UR.Wait_Turns + 1;
            if UR.Wait_Turns > 40 then
               UR.Sea_Target := False;
               UR.Job := Task_None;
            end if;
         end if;
         return True;
      end if;
      S := Move_Towards (U, G.Cities (Port).X, G.Cities (Port).Y);
      if S = Stuck then
         UR.Sea_Target := False;
         UR.Job := Task_None;
      end if;
      return True;
   end Sea_Travel;

   procedure Ship_AI (U : Unit_Id) is
      UR  : Unit_Rec renames G.Units (U);
      P   : constant Player_Index := UR.Owner;
      Cap : constant Natural :=
        (if Is_Land_Transport (UR.Kind) then Unit_Table (UR.Kind).Capacity
         else 0);
      Cargo : constant Natural := Cargo_Count (U);
      S   : Path_Status;
      pragma Unreferenced (S);

      procedure Go_Home is
         C : constant City_Id := Nearest_City (P, UR.X, UR.Y);
      begin
         if C /= No_City and then Is_Coastal (G.Cities (C).X, G.Cities (C).Y)
         then
            if Move_Towards (U, G.Cities (C).X, G.Cities (C).Y) = Arrived
            then
               Fortify (U);
            end if;
         else
            Fortify (U);
         end if;
      end Go_Home;
   begin
      UR.Order := No_Order;
      if Cap = 0 then
         if not Try_Attack_Adjacent (U, 0.6) then
            if G.Turn > 300 or else not Explore_Step (U) then
               Go_Home;
            end if;
         end if;
         return;
      end if;

      if Cargo > 0 then
         --  wait in port for more passengers
         if City_At (UR.X, UR.Y) /= No_City and then Cargo < Cap
           and then UR.Wait_Turns < 3
           and then Waiting_Sea (P) > 0
         then
            UR.Wait_Turns := UR.Wait_Turns + 1;
            UR.Moves := 0;
            return;
         end if;
         Sail_And_Land (U);
         if G.Units (U).Alive and then UR.Wait_Turns > 8 then
            --  cannot land anywhere: give up and go home
            declare
               Cur : Unit_Id := G.Map (UR.X, UR.Y).Units;
            begin
               while Cur /= No_Unit loop
                  if G.Units (Cur).Carried_By = U then
                     G.Units (Cur).Sea_Target := False;
                     G.Units (Cur).Job := Task_None;
                  end if;
                  Cur := G.Units (Cur).Next;
               end loop;
            end;
            UR.Wait_Turns := 0;
            Go_Home;
         end if;
         return;
      end if;

      UR.Wait_Turns := 0;
      if Waiting_Sea (P) > 0 then
         for W in Unit_Index loop
            if G.Units (W).Alive and then G.Units (W).Owner = P
              and then G.Units (W).Sea_Target
              and then G.Units (W).Carried_By = No_Unit
            then
               declare
                  Port : constant City_Id := Port_For (W);
               begin
                  if Port /= No_City then
                     if UR.X = G.Cities (Port).X and then UR.Y = G.Cities (Port).Y
                     then
                        UR.Moves := 0;    --  wait for boarding
                     else
                        S := Move_Towards (U, G.Cities (Port).X,
                                           G.Cities (Port).Y);
                     end if;
                     return;
                  end if;
               end;
            end if;
         end loop;
      end if;
      if G.Turn > 300 or else not Explore_Step (U) then
         Go_Home;
      end if;
   end Ship_AI;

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
      if At_War_Any (P) or else Barbarians_Near (P, 12) or else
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

   function Find_Overseas_Target (U : Unit_Id; TX, TY : out Integer)
     return Boolean
   is
      UR     : Unit_Rec renames G.Units (U);
      P      : constant Player_Index := UR.Owner;
      Home   : constant Natural := Continent_Of (UR.X, UR.Y);
      Best_D : Natural := Natural'Last;
   begin
      TX := -1;
      TY := -1;
      if not Can_Ferry (P) or else Port_For (U) = No_City
        or else Waiting_Sea (P) > 8
      then
         return False;
      end if;
      for C in City_Index loop
         declare
            CR : City_Rec renames G.Cities (C);
         begin
            if CR.Alive and then At_War (P, CR.Owner)
              and then (CR.Owner /= Barbarian
                        or else Dist (UR.X, UR.Y, CR.X, CR.Y) <= 15)
              and then Continent_Of (CR.X, CR.Y) /= Home
              and then Explored (P, CR.X, CR.Y)
              and then Dist (UR.X, UR.Y, CR.X, CR.Y) < Best_D
            then
               Best_D := Dist (UR.X, UR.Y, CR.X, CR.Y);
               TX := CR.X;
               TY := CR.Y;
            end if;
         end;
      end loop;
      return TX >= 0;
   end Find_Overseas_Target;

   ------------------------------------------------------------------
   --  Armies: gather near the target, then assault together
   ------------------------------------------------------------------
   function Is_Siege (K : Unit_Kind) return Boolean is
     (K in Catapult | Cannon | Artillery);

   --  Our attack-task units within R tiles of (X, Y).
   function Group_Near (P : Player_Index; X, Y, R : Integer) return Natural is
      N : Natural := 0;
   begin
      for V in Unit_Index loop
         if G.Units (V).Alive and then G.Units (V).Owner = P
           and then G.Units (V).Job = Task_Attack
           and then G.Units (V).Carried_By = No_Unit
           and then Dist (G.Units (V).X, G.Units (V).Y, X, Y) <= R
         then
            N := N + 1;
         end if;
      end loop;
      return N;
   end Group_Near;

   --  Walk along the path towards (TX, TY) but stop once within Stop
   --  tiles.  Returns False when no progress is possible.
   function Approach (U : Unit_Id; TX, TY, Stop : Integer) return Boolean is
      NX, NY : Integer;
      R      : Move_Result;
   begin
      for Step in 1 .. 12 loop
         exit when not G.Units (U).Alive or else G.Units (U).Moves <= 0;
         exit when Dist (G.Units (U).X, G.Units (U).Y, TX, TY) <= Stop;
         Paths.Flood (U, 2000, TX, TY);
         if not Paths.First_Step (TX, TY, NX, NY) then
            return False;
         end if;
         if Tile_Owner (NX, NY) /= No_Player
           and then Tile_Owner (NX, NY) /= G.Units (U).Owner
         then
            return Step > 1;
         end if;
         R := Move (U, NX, NY);
         if R = No_Moves then
            exit;
         elsif R /= Moved then
            return Step > 1;
         end if;
      end loop;
      return True;
   end Approach;

   --  Step next to the target onto the best defensive free tile.
   function Close_In (U : Unit_Id; TX, TY : Integer) return Boolean is
      UR     : Unit_Rec renames G.Units (U);
      Best   : Integer := 0;
      Best_V : Integer := -1;
      R      : Move_Result;
   begin
      for D in 1 .. 8 loop
         declare
            NX : constant Integer := Wrap_X (UR.X + Dir_DX (D));
            NY : constant Integer := UR.Y + Dir_DY (D);
         begin
            if On_Map (NY) and then Dist (NX, NY, TX, TY) = 1
              and then G.Map (NX, NY).Terrain /= Ocean
              and then (Tile_Owner (NX, NY) = No_Player
                        or else Tile_Owner (NX, NY) = UR.Owner)
            then
               declare
                  V : constant Integer :=
                    Terrain_Table (G.Map (NX, NY).Terrain).Defense
                    + (if G.Map (NX, NY).River then 25 else 0)
                    + 10 * Units_On (NX, NY);   --  join the stack
               begin
                  if V > Best_V then
                     Best_V := V;
                     Best := D;
                  end if;
               end;
            end if;
         end;
      end loop;
      if Best = 0 then
         return False;
      end if;
      R := Move (U, UR.X + Dir_DX (Best), UR.Y + Dir_DY (Best));
      return R = Moved;
   end Close_In;

   --  Strike enemy units roaming near our cities.
   function Hunt (U : Unit_Id) return Boolean is
      UR     : Unit_Rec renames G.Units (U);
      P      : constant Player_Index := UR.Owner;
      Best   : Unit_Id := No_Unit;
      Best_V : Float := 0.6;
   begin
      if Unit_Table (UR.Kind).Attack = 0
        or else (City_At (UR.X, UR.Y) /= No_City
                 and then Defenders_In (City_At (UR.X, UR.Y)) <= 1)
      then
         return False;
      end if;
      for E in Unit_Index loop
         if G.Units (E).Alive and then At_War (P, G.Units (E).Owner)
           and then G.Map (G.Units (E).X, G.Units (E).Y).Terrain /= Ocean
           and then G.Map (G.Units (E).X, G.Units (E).Y).City = No_City
           and then Dist (UR.X, UR.Y, G.Units (E).X, G.Units (E).Y) <= 3
         then
            declare
               C : constant City_Id :=
                 Nearest_City (P, G.Units (E).X, G.Units (E).Y);
            begin
               if C /= No_City
                 and then Dist (G.Cities (C).X, G.Cities (C).Y,
                                G.Units (E).X, G.Units (E).Y) <= 3
               then
                  declare
                     D : constant Unit_Id :=
                       Best_Defender (G.Units (E).X, G.Units (E).Y, U);
                     V : constant Float := Win_Chance (U, D);
                  begin
                     if V > Best_V then
                        Best_V := V;
                        Best := E;
                     end if;
                  end;
               end if;
            end;
         end if;
      end loop;
      if Best = No_Unit then
         return False;
      end if;
      declare
         EX : constant Integer := G.Units (Best).X;
         EY : constant Integer := G.Units (Best).Y;
      begin
         if Dist (UR.X, UR.Y, EX, EY) > 1 then
            if not Approach (U, EX, EY, 1) then
               return False;
            end if;
         end if;
         if G.Units (U).Alive and then G.Units (U).Moves > 0
           and then Dist (UR.X, UR.Y, EX, EY) = 1
         then
            return Try_Attack_Adjacent (U, 0.55);
         end if;
         return True;
      end;
   end Hunt;

   --  One step of a city assault.  Returns True when the unit is done.
   function Assault (U : Unit_Id; TX, TY : Integer) return Boolean is
      UR   : Unit_Rec renames G.Units (U);
      P    : constant Player_Index := UR.Owner;
      C    : constant City_Id := City_At (TX, TY);
      Need : constant Natural :=
        Natural'Min (6, 3 + (if C /= No_City then Defenders_In (C) / 2
                             else 0)
                        + (if C /= No_City
                             and then Has_Building (C, City_Walls)
                           then 1 else 0));
      Ready : Boolean;
      D    : constant Natural := Dist (UR.X, UR.Y, TX, TY);
   begin
      if UR.Target_X /= TX or else UR.Target_Y /= TY then
         UR.Target_X := TX;
         UR.Target_Y := TY;
         UR.Wait_Turns := 0;
      end if;
      Ready := Group_Near (P, TX, TY, 2) >= Need or else UR.Wait_Turns > 6;
      if D > 2 then
         if not Approach (U, TX, TY, 2) then
            Fortify (U);
            return True;
         end if;
         return G.Units (U).Alive and then G.Units (U).Moves <= 0;
      elsif D = 2 then
         if not Ready then
            UR.Wait_Turns := UR.Wait_Turns + 1;
            Fortify (U);
            return True;
         end if;
         if UR.Wait_Turns > 25 then
            UR.Job := Task_None;
            return True;
         end if;
         if not Close_In (U, TX, TY) then
            if not Approach (U, TX, TY, 1) then
               Fortify (U);
               return True;
            end if;
         end if;
         return not G.Units (U).Alive or else G.Units (U).Moves <= 0;
      else
         if not Ready then
            UR.Wait_Turns := UR.Wait_Turns + 1;
            if not Try_Attack_Adjacent (U, 0.6) then
               Fortify (U);
            end if;
            return True;
         end if;
         if G.Map (Wrap_X (TX), TY).Units = No_Unit then
            --  defenders gone: march in
            return Try_Attack_Adjacent (U, 0.0) or else True;
         end if;
         --  Will the whole group, attacking one after another this turn,
         --  get through the garrison?  Each blow weakens the defenders.
         declare
            Expected : Float := 0.0;
            Defs     : constant Natural := Units_On (TX, TY);
         begin
            for V in Unit_Index loop
               if G.Units (V).Alive and then G.Units (V).Owner = P
                 and then G.Units (V).Job = Task_Attack
                 and then G.Units (V).Moves > 0
                 and then Unit_Table (G.Units (V).Kind).Attack > 0
                 and then Dist (G.Units (V).X, G.Units (V).Y, TX, TY) = 1
               then
                  Expected := Expected
                    + Win_Chance (V, Best_Defender (TX, TY, V)) * 1.6;
               end if;
            end loop;
            if Expected >= Float (Defs) * 0.7 or else UR.Wait_Turns > 12 then
               if not Try_Attack_Adjacent
                 (U, (if Is_Siege (UR.Kind) then 0.0 else 0.02))
               then
                  Fortify (U);
               end if;
            else
               UR.Wait_Turns := UR.Wait_Turns + 1;
               if UR.Wait_Turns > 20 then
                  UR.Job := Task_None;   --  hopeless: go home
               end if;
               if not Try_Attack_Adjacent (U, 0.6) then
                  Fortify (U);
               end if;
            end if;
         end;
         return True;
      end if;
   end Assault;

   procedure Military_AI (U : Unit_Id) is
      UR : Unit_Rec renames G.Units (U);
      P  : constant Player_Index := UR.Owner;
      S  : Path_Status;
      TX, TY : Integer;
      Guard : Natural := 0;
   begin
      if UR.Carried_By /= No_Unit then
         return;
      end if;
      loop
         Guard := Guard + 1;
         exit when Guard > 4 or else not G.Units (U).Alive
           or else G.Units (U).Moves <= 0;
         if UR.Sea_Target then
            exit when Sea_Travel (U);
         end if;

         --  opportunistic attacks, and hunting raiders near our cities
         if Try_Attack_Adjacent
           (U, (if UR.Job = Task_Attack then 0.55 else 0.7))
         then
            null;
         elsif (UR.Job = Task_Attack
                or else Unit_Table (UR.Kind).Attack
                  > Unit_Table (UR.Kind).Defense)
           and then Hunt (U)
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
                  if not At_War_Any (P) and then not Barbarians_Near (P, 12)
                  then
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
                     exit when Assault (U, TX, TY);
                  elsif Find_Overseas_Target (U, TX, TY) then
                     UR.Target_X := TX;
                     UR.Target_Y := TY;
                     UR.Sea_Target := True;
                     UR.Wait_Turns := 0;
                     exit;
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

   --  What a computer diplomat would do at city C (or None).
   function Mission (U : Unit_Id; C : City_Id; A : out Spy_Action)
     return Integer
   is
      P : constant Player_Index := G.Units (U).Owner;
      Q : constant Player_Index := G.Cities (C).Owner;
      PR : Player_Rec renames G.Players (P);
   begin
      A := Act_Investigate;
      if Q /= Barbarian and then not PR.Embassy (Q) then
         A := Act_Embassy;
         return 50;
      end if;
      if At_War (P, Q) then
         if not G.Cities (C).Buildings (Palace)
           and then PR.Gold >= Incite_Cost (C) * 13 / 10
         then
            A := Act_Incite;
            return 80;
         end if;
         if not G.Cities (C).Stolen (P) then
            A := Act_Steal;
            return 40;
         end if;
         A := Act_Sabotage;
         return 20;
      end if;
      if PR.Aggression >= 1 and then PR.Attitude (Q) < 0
        and then not G.Cities (C).Stolen (P)
      then
         A := Act_Steal;
         return 25;
      end if;
      return -1;
   end Mission;

   procedure Diplomat_AI (U : Unit_Id) is
      UR     : Unit_Rec renames G.Units (U);
      Cont   : constant Natural := Continent_Of (UR.X, UR.Y);
      Best   : City_Id := No_City;
      Best_V : Integer := 0;
      A      : Spy_Action;
      S      : Path_Status;
      pragma Unreferenced (S);
   begin
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner /= UR.Owner
           and then Continent_Of (G.Cities (C).X, G.Cities (C).Y) = Cont
           and then Explored (UR.Owner, G.Cities (C).X, G.Cities (C).Y)
         then
            declare
               V : constant Integer :=
                 Mission (U, C, A)
                 - Dist (UR.X, UR.Y, G.Cities (C).X, G.Cities (C).Y);
            begin
               if V > Best_V then
                  Best_V := V;
                  Best := C;
               end if;
            end;
         end if;
      end loop;
      if Best = No_City then
         UR.Wait_Turns := UR.Wait_Turns + 1;
         if UR.Wait_Turns > 30 then
            Disband (U);
         else
            Fortify (U);
         end if;
         return;
      end if;
      UR.Wait_Turns := 0;
      if Dist (UR.X, UR.Y, G.Cities (Best).X, G.Cities (Best).Y) > 1 then
         S := Move_Towards (U, G.Cities (Best).X, G.Cities (Best).Y);
      end if;
      if G.Units (U).Alive and then G.Units (U).Moves > 0
        and then Dist (UR.X, UR.Y, G.Cities (Best).X, G.Cities (Best).Y) <= 1
        and then Mission (U, Best, A) > 0
      then
         Spy_Act (U, Best, A);
      end if;
   end Diplomat_AI;

   procedure Caravan_AI (U : Unit_Id) is
      UR     : Unit_Rec renames G.Units (U);
      P      : constant Player_Index := UR.Owner;
      Cont   : constant Natural := Continent_Of (UR.X, UR.Y);
      Best   : City_Id := No_City;
      Best_V : Integer := 0;
      S      : Path_Status;
      T      : City_Id;
   begin
      --  pick a destination
      if UR.Job /= Task_Trade or else City_At (UR.Target_X, UR.Target_Y)
                                         = No_City
      then
         for C in City_Index loop
            declare
               CR : City_Rec renames G.Cities (C);
               V  : Integer := 0;
            begin
               if CR.Alive and then Continent_Of (CR.X, CR.Y) = Cont
                 and then not At_War (P, CR.Owner)
               then
                  if Can_Help_Wonder (U, C) then
                     V := 60;
                  elsif Can_Trade_Route (U, C) then
                     V := Route_Bonus (U, C);
                  end if;
                  V := V - Dist (UR.X, UR.Y, CR.X, CR.Y);
                  if V > Best_V then
                     Best_V := V;
                     Best := C;
                  end if;
               end if;
            end;
         end loop;
         if Best = No_City then
            Disband (U);
            return;
         end if;
         UR.Job := Task_Trade;
         UR.Target_X := G.Cities (Best).X;
         UR.Target_Y := G.Cities (Best).Y;
      end if;
      T := City_At (UR.Target_X, UR.Target_Y);
      S := Move_Towards (U, UR.Target_X, UR.Target_Y);
      if not G.Units (U).Alive then
         return;
      end if;
      if S = Arrived or else Dist (UR.X, UR.Y, UR.Target_X, UR.Target_Y) <= 1
      then
         if Can_Help_Wonder (U, T) then
            Help_Wonder (U, T);
         elsif Can_Trade_Route (U, T) then
            Establish_Route (U, T);
         else
            UR.Job := Task_None;
         end if;
      elsif S = Stuck then
         UR.Job := Task_None;
         UR.Wait_Turns := UR.Wait_Turns + 1;
         if UR.Wait_Turns > 5 then
            Disband (U);
         end if;
      end if;
   end Caravan_AI;

   ------------------------------------------------------------------
   --  Aircraft
   ------------------------------------------------------------------
   --  Fly one tile at a time towards (TX, TY) through free or own tiles,
   --  stopping at distance Stop.  True if it got there.
   function Fly (U : Unit_Id; TX, TY, Stop : Integer) return Boolean is
      UR : Unit_Rec renames G.Units (U);
      P  : constant Player_Index := UR.Owner;
   begin
      for Step in 1 .. 40 loop
         if not UR.Alive then
            return False;
         end if;
         if Dist (UR.X, UR.Y, TX, TY) <= Stop then
            return True;
         end if;
         exit when UR.Moves <= 0;
         declare
            Best_D : Natural := Dist (UR.X, UR.Y, TX, TY);
            BX, BY : Integer := -1;
         begin
            for D in 1 .. 8 loop
               declare
                  NX : constant Integer := Wrap_X (UR.X + Dir_DX (D));
                  NY : constant Integer := UR.Y + Dir_DY (D);
                  O  : Player_Id;
               begin
                  if On_Map (NY) then
                     O := Tile_Owner (NX, NY);
                     if (O = No_Player or else O = P)
                       and then Dist (NX, NY, TX, TY) < Best_D
                     then
                        Best_D := Dist (NX, NY, TX, TY);
                        BX := NX;
                        BY := NY;
                     end if;
                  end if;
               end;
            end loop;
            exit when BX < 0;
            exit when Move (U, BX, BY) /= Moved;
         end;
      end loop;
      return UR.Alive and then Dist (UR.X, UR.Y, TX, TY) <= Stop;
   end Fly;

   procedure Return_To_Base (U : Unit_Id) is
      UR : Unit_Rec renames G.Units (U);
      C  : constant City_Id := Nearest_City (UR.Owner, UR.X, UR.Y);
   begin
      if C /= No_City and then not At_Base (U) then
         if Fly (U, G.Cities (C).X, G.Cities (C).Y, 0) then
            UR.Order := Sentry;
         end if;
      end if;
   end Return_To_Base;

   procedure Nuke_AI (U : Unit_Id) is
      UR     : Unit_Rec renames G.Units (U);
      P      : constant Player_Index := UR.Owner;
      Reach  : constant Integer := Full_Moves (U) / 3 - 1;
      Best   : City_Id := No_City;
      Best_V : Integer := 0;
   begin
      if not At_Base (U) then
         Return_To_Base (U);
         return;
      end if;
      for C in City_Index loop
         declare
            CR : City_Rec renames G.Cities (C);
         begin
            if CR.Alive and then CR.Owner /= P
              and then CR.Owner /= Barbarian
              and then At_War (P, CR.Owner)
              and then CR.Size >= 6
              and then Dist (UR.X, UR.Y, CR.X, CR.Y) <= Reach
              and then SDI_Protects (P, CR.X, CR.Y) = No_City
              and then CR.Size * 10 - Dist (UR.X, UR.Y, CR.X, CR.Y) > Best_V
            then
               Best_V := CR.Size * 10 - Dist (UR.X, UR.Y, CR.X, CR.Y);
               Best := C;
            end if;
         end;
      end loop;
      if Best = No_City then
         UR.Moves := 0;
         return;
      end if;
      if Fly (U, G.Cities (Best).X, G.Cities (Best).Y, 1)
        and then UR.Alive
      then
         declare
            R : constant Move_Result :=
              Move (U, G.Cities (Best).X, G.Cities (Best).Y);
            pragma Unreferenced (R);
         begin
            null;
         end;
      end if;
      if G.Units (U).Alive then
         Return_To_Base (U);
      end if;
   end Nuke_AI;

   procedure Air_AI (U : Unit_Id) is
      UR     : Unit_Rec renames G.Units (U);
      P      : constant Player_Index := UR.Owner;
      Reach  : constant Integer := (Full_Moves (U) / 3 - 1) / 2;
      Best_X, Best_Y : Integer := -1;
      Best_V : Float := 0.0;
   begin
      UR.Order := No_Order;
      if UR.Kind = Nuclear then
         Nuke_AI (U);
         return;
      end if;
      if not At_Base (U) then
         Return_To_Base (U);
         return;
      end if;
      if UR.HP < Max_HP (UR.Kind) / 2 then
         UR.Moves := 0;   --  repair first
         return;
      end if;
      for DY in -Reach .. Reach loop
         for DX in -Reach .. Reach loop
            declare
               X : constant Integer := Wrap_X (UR.X + DX);
               Y : constant Integer := UR.Y + DY;
            begin
               if On_Map (Y) and then G.Map (X, Y).Units /= No_Unit
                 and then G.Units (G.Map (X, Y).Units).Owner /= P
                 and then At_War (P, G.Units (G.Map (X, Y).Units).Owner)
                 and then Can_Attack_Tile (U, X, Y)
               then
                  declare
                     D : constant Unit_Id := Best_Defender (X, Y, U);
                     W : constant Float := Win_Chance (U, D);
                     V : constant Float :=
                       W * Float (Unit_Table (G.Units (D).Kind).Cost
                                  * Units_On (X, Y));
                  begin
                     if W >= 0.65 and then V > Best_V then
                        Best_V := V;
                        Best_X := X;
                        Best_Y := Y;
                     end if;
                  end;
               end if;
            end;
         end loop;
      end loop;
      if Best_X < 0 then
         UR.Moves := 0;
         return;
      end if;
      if Fly (U, Best_X, Best_Y, 1) and then UR.Alive and then UR.Moves > 0
      then
         declare
            R : constant Move_Result := Move (U, Best_X, Best_Y);
            pragma Unreferenced (R);
         begin
            null;
         end;
      end if;
      if G.Units (U).Alive then
         Return_To_Base (U);
      end if;
   end Air_AI;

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
            elsif Is_Air (U) then
               Air_AI (U);
            elsif G.Units (U).Carried_By /= No_Unit then
               null;   --  passengers wait for their ship
            elsif Is_Ship (U) then
               Ship_AI (U);
            elsif G.Units (U).Kind = Caravan then
               Caravan_AI (U);
            elsif G.Units (U).Kind in Diplomat | Spy then
               Diplomat_AI (U);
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
