-- ***************************************************************************
--                          Ada Empires - Barbarians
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

with Civ_Types; use Civ_Types;
with Rules; use Rules;
with World; use World;
with Logic; use Logic;
with AI;
with Rng;

package body Barbarians is

   Max_Barbarian_Units : constant := 40;

   function Era_Unit return Unit_Kind is
      R : constant Integer := Rng.Range_Int (1, 3);
   begin
      if G.Turn < 100 then
         return (case R is when 1 => Legion, when 2 => Archers,
                 when others => Horsemen);
      elsif G.Turn < 200 then
         return (case R is when 1 => Knights, when 2 => Legion,
                 when others => Catapult);
      elsif G.Turn < 300 then
         return (case R is when 1 => Musketeers, when 2 => Knights,
                 when others => Cannon);
      else
         return (case R is when 1 => Riflemen, when 2 => Cannon,
                 when others => Artillery);
      end if;
   end Era_Unit;

   function Era_Ship return Unit_Kind is
   begin
      if G.Turn < 150 then
         return Trireme;
      elsif G.Turn < 260 then
         return Caravel;
      else
         return Frigate;
      end if;
   end Era_Ship;

   function Raid_Size return Positive is
   begin
      return Positive'Min (5, 2 + Rng.Range_Int (0, 1 + G.Turn / 120)
                              + (if G.Difficulty = 2 then 1 else 0));
   end Raid_Size;

   --  A random living city of a real civilization.
   function Random_Target (Coastal : Boolean) return City_Id is
      Cands : array (1 .. Max_Cities) of City_Id;
      N     : Natural := 0;
   begin
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner /= Barbarian
           and then G.Cities (C).Size >= (if G.Turn < 120 then 3 else 2)
           and then (not Coastal
                     or else Is_Coastal (G.Cities (C).X, G.Cities (C).Y))
         then
            N := N + 1;
            Cands (N) := C;
         end if;
      end loop;
      if N = 0 then
         return No_City;
      end if;
      return Cands (Rng.Range_Int (1, N));
   end Random_Target;

   procedure Warn (C : City_Id; How : String) is
   begin
      if G.Cities (C).Owner = Human then
         Notify ("Barbarians " & How & " near " & City_Name (C) & "!");
      end if;
   end Warn;

   procedure Land_Uprising is
      C : constant City_Id := Random_Target (Coastal => False);
      Cont : Natural;
   begin
      if C = No_City then
         return;
      end if;
      Cont := G.Map (G.Cities (C).X, G.Cities (C).Y).Continent;
      for Try in 1 .. 60 loop
         declare
            X : constant Integer :=
              Wrap_X (G.Cities (C).X + Rng.Range_Int (-7, 7));
            Y : constant Integer := G.Cities (C).Y + Rng.Range_Int (-7, 7);
            D : constant Natural := Dist (X, Y, G.Cities (C).X, G.Cities (C).Y);
         begin
            if On_Map (Y) and then D >= 4
              and then G.Map (X, Y).Terrain /= Ocean
              and then G.Map (X, Y).Continent = Cont
              and then G.Map (X, Y).City = No_City
              and then G.Map (X, Y).Units = No_Unit
              and then G.Map (X, Y).Worked_By = No_City
            then
               for I in 1 .. Raid_Size loop
                  declare
                     U : constant Unit_Id :=
                       Create_Unit (Barbarian, Era_Unit, X, Y);
                  begin
                     if U /= No_Unit then
                        G.Units (U).Target_X := G.Cities (C).X;
                        G.Units (U).Target_Y := G.Cities (C).Y;
                     end if;
                  end;
               end loop;
               Warn (C, "have risen up");
               return;
            end if;
         end;
      end loop;
   end Land_Uprising;

   procedure Sea_Raid is
      C : constant City_Id := Random_Target (Coastal => True);
   begin
      if C = No_City then
         return;
      end if;
      for Try in 1 .. 60 loop
         declare
            X : constant Integer :=
              Wrap_X (G.Cities (C).X + Rng.Range_Int (-6, 6));
            Y : constant Integer := G.Cities (C).Y + Rng.Range_Int (-6, 6);
            D : constant Natural := Dist (X, Y, G.Cities (C).X, G.Cities (C).Y);
         begin
            if On_Map (Y) and then D >= 3
              and then G.Map (X, Y).Terrain = Ocean
              and then G.Map (X, Y).Units = No_Unit
            then
               declare
                  Ship : constant Unit_Id :=
                    Create_Unit (Barbarian, Era_Ship, X, Y);
                  Cap  : Natural;
               begin
                  if Ship = No_Unit then
                     return;
                  end if;
                  if not Terrain_Ok (Ship, X, Y) then
                     Kill_Unit (Ship);
                  else
                     Cap := Natural'Min (Unit_Table (G.Units (Ship).Kind)
                                         .Capacity, Raid_Size);
                     for I in 1 .. Cap loop
                        declare
                           U : constant Unit_Id :=
                             Create_Unit (Barbarian, Era_Unit, X, Y);
                        begin
                           if U /= No_Unit then
                              G.Units (U).Carried_By := Ship;
                              G.Units (U).Order := Sentry;
                              G.Units (U).Sea_Target := True;
                              G.Units (U).Target_X := G.Cities (C).X;
                              G.Units (U).Target_Y := G.Cities (C).Y;
                           end if;
                        end;
                     end loop;
                     Warn (C, "ships have been sighted");
                     return;
                  end if;
               end;
            end if;
         end;
      end loop;
   end Sea_Raid;

   procedure Spawn is
      Start : constant Natural := (case G.Difficulty is
                                      when 0 => 90, when 1 => 60,
                                      when others => 40);
      Chance : Natural;
   begin
      if G.Turn < Start or else Unit_Count (Barbarian) >= Max_Barbarian_Units
        or else City_Count (Barbarian) >= 4
      then
         return;
      end if;
      Chance := 3 + G.Difficulty * 2 + Natural'Min (6, G.Turn / 60);
      if Rng.Chance (Chance) then
         if Rng.Chance (50) then
            Sea_Raid;
         else
            Land_Uprising;
         end if;
      end if;
   end Spawn;

   function Attack_Adjacent (U : Unit_Id; Threshold : Float) return Boolean is
      UR : Unit_Rec renames G.Units (U);
      Best_D : Natural := 0;
      Best_V : Float := Threshold;
      R : Move_Result;
      pragma Unreferenced (R);
   begin
      for D in 1 .. 8 loop
         declare
            NX : constant Integer := Wrap_X (UR.X + Dir_DX (D));
            NY : constant Integer := UR.Y + Dir_DY (D);
            Own : Player_Id;
         begin
            if On_Map (NY) then
               Own := Tile_Owner (NX, NY);
               if Own /= No_Player and then Own /= Barbarian then
                  if G.Map (NX, NY).Units = No_Unit then
                     if G.Map (NX, NY).City /= No_City then
                        R := Move (U, NX, NY);   --  take the empty city
                        return True;
                     end if;
                  elsif Can_Attack_Tile (U, NX, NY) then
                     declare
                        V : constant Float :=
                          Win_Chance (U, Best_Defender (NX, NY, U));
                     begin
                        if V > Best_V then
                           Best_V := V;
                           Best_D := D;
                        end if;
                     end;
                  end if;
               end if;
            end if;
         end;
      end loop;
      if Best_D /= 0 then
         R := Move (U, UR.X + Dir_DX (Best_D), UR.Y + Dir_DY (Best_D));
         return True;
      end if;
      return False;
   end Attack_Adjacent;

   function Nearest_Target (U : Unit_Id; TX, TY : out Integer)
     return Boolean
   is
      UR : Unit_Rec renames G.Units (U);
      Best : Natural := 16;
   begin
      TX := -1;
      TY := -1;
      for C in City_Index loop
         declare
            CR : City_Rec renames G.Cities (C);
         begin
            if CR.Alive and then CR.Owner /= Barbarian
              and then G.Map (CR.X, CR.Y).Continent
                = G.Map (UR.X, UR.Y).Continent
              and then Dist (UR.X, UR.Y, CR.X, CR.Y) < Best
            then
               Best := Dist (UR.X, UR.Y, CR.X, CR.Y);
               TX := CR.X;
               TY := CR.Y;
            end if;
         end;
      end loop;
      return TX >= 0;
   end Nearest_Target;

   procedure Land_Unit (U : Unit_Id) is
      UR : Unit_Rec renames G.Units (U);
      TX, TY : Integer;
      S : Path_Status;
      C : constant City_Id := City_At (UR.X, UR.Y);
   begin
      --  garrison captured cities with one unit
      if C /= No_City and then Units_On (UR.X, UR.Y) = 1 then
         if not Attack_Adjacent (U, 0.7) then
            Fortify (U);
         end if;
         return;
      end if;
      for Step in 1 .. 3 loop
         exit when not G.Units (U).Alive or else G.Units (U).Moves <= 0;
         if Attack_Adjacent (U, (if Step = 1 then 0.35 else 0.25)) then
            null;
         elsif Nearest_Target (U, TX, TY) then
            UR.Wait_Turns := 0;
            S := Move_Towards (U, TX, TY);
            if S /= Underway then
               if not Attack_Adjacent (U, 0.15) then
                  Fortify (U);
               end if;
               exit;
            end if;
         else
            UR.Wait_Turns := UR.Wait_Turns + 1;
            if UR.Wait_Turns > 12 then
               Kill_Unit (U);    --  the horde disperses
            else
               Fortify (U);
            end if;
            exit;
         end if;
      end loop;
   end Land_Unit;

   procedure Choose_City_Production is
   begin
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner = Barbarian then
            declare
               K : Unit_Kind := Warriors;
            begin
               if Unit_Count (Barbarian) >= Max_Barbarian_Units / 2 then
                  --  enough raiders: just fortify the town
                  for B in Building_Kind loop
                     if B not in Wonder_Kind and then Can_Build (C, B) then
                        Set_Production (C, (Is_Unit => False, Unit => Warriors,
                                            Building => B));
                        exit;
                     end if;
                  end loop;
                  goto Next_City;
               end if;
               for U in Unit_Kind loop
                  if Unit_Table (U).Military and then not Unit_Table (U).Ship
                    and then Can_Build_Unit (C, U)
                    and then Unit_Table (U).Attack >= Unit_Table (K).Attack
                  then
                     K := U;
                  end if;
               end loop;
               Set_Production (C, (Is_Unit => True, Unit => K,
                                   Building => Barracks));
            end;
            <<Next_City>>
         end if;
      end loop;
   end Choose_City_Production;

   procedure Play_Turn is
   begin
      if not G.Barbarians or else not G.Players (Barbarian).Alive then
         return;
      end if;
      --  barbarians learn what the world knows, slowly
      for T in Real_Tech loop
         if not Has_Tech (Barbarian, T) then
            declare
               Known_By : Natural := 0;
            begin
               for P in 1 .. G.Num_Players loop
                  if G.Players (P).Alive and then Has_Tech (P, T) then
                     Known_By := Known_By + 1;
                  end if;
               end loop;
               if Known_By * 2 > Natural (G.Num_Players) then
                  G.Players (Barbarian).Techs (T) := True;
               end if;
            end;
         end if;
      end loop;
      Choose_City_Production;
      Spawn;
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Owner = Barbarian
           and then G.Units (U).Moves > 0
         then
            if G.Units (U).Order = Fortified then
               G.Units (U).Order := No_Order;
            end if;
            if Is_Ship (U) then
               if Cargo_Count (U) > 0 then
                  AI.Sail_And_Land (U);
                  if G.Units (U).Alive then
                     G.Units (U).Wait_Turns := G.Units (U).Wait_Turns + 1;
                     if G.Units (U).Wait_Turns > 15 then
                        Kill_Unit (U);
                     end if;
                  end if;
               else
                  Kill_Unit (U);   --  empty raider ships sail off
               end if;
            elsif G.Units (U).Carried_By = No_Unit then
               Land_Unit (U);
            end if;
         end if;
      end loop;
      Update_Visibility (Barbarian);
   end Play_Turn;

end Barbarians;
