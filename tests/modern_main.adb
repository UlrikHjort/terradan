-- ***************************************************************************
--                         Ada Empires - Modern_Main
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

--  Scripted checks of the modern-age rules: pollution and clean-up,
--  global warming, aircraft fuel and carriers, air combat restrictions,
--  nuclear strikes and SDI defence.
with Ada.Text_IO; use Ada.Text_IO;
with Ada.Command_Line;
with Civ_Types; use Civ_Types;
with Rules; use Rules;
with World; use World;
with Logic; use Logic;
with Setup;
with Game_Flow;
with Test_Paths;

procedure Modern_Main is
   Failures : Natural := 0;

   procedure Check (Ok : Boolean; What : String) is
   begin
      if Ok then
         Put_Line ("  ok   " & What);
      else
         Put_Line ("  FAIL " & What);
         Failures := Failures + 1;
      end if;
   end Check;

   Opt : Setup.Game_Options;
   C1, C2 : City_Id := No_City;
   CX, CY : Integer;

   --  A free land tile (no city, no units) at distance D from (X, Y).
   function Free_Land (X, Y, D : Integer; FX, FY : out Integer)
     return Boolean is
   begin
      for DY in -D .. D loop
         for DX in -D .. D loop
            if Integer'Max (abs DX, abs DY) = D
              and then On_Map (Y + DY)
              and then Is_Land (X + DX, Y + DY)
              and then G.Map (Wrap_X (X + DX), Y + DY).City = No_City
              and then G.Map (Wrap_X (X + DX), Y + DY).Units = No_Unit
            then
               FX := Wrap_X (X + DX);
               FY := Y + DY;
               return True;
            end if;
         end loop;
      end loop;
      return False;
   end Free_Land;

   function Id (U : Unit_Id) return Unit_Id is (U);
begin
   Opt.Seed := 5;
   Opt.Num_AI := 2;
   Opt.Size := Setup.Small;
   Opt.Barbarians := False;
   Setup.New_Game (Opt);
   Game_Flow.Autosave_Enabled := False;
   for T in Real_Tech loop
      G.Players (Human).Techs (T) := True;
   end loop;
   for U in Unit_Index loop
      if G.Units (U).Alive and then G.Units (U).Owner = Human
        and then G.Units (U).Kind = Settlers and then C1 = No_City
      then
         CX := G.Units (U).X;
         CY := G.Units (U).Y;
         Found_City (U);
         C1 := City_At (CX, CY);
      end if;
   end loop;
   Check (C1 /= No_City, "human city founded");
   C2 := Capital (2);
   if C2 = No_City then
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Owner = 2
           and then G.Units (U).Kind = Settlers and then C2 = No_City
         then
            declare
               X : constant Integer := G.Units (U).X;
               Y : constant Integer := G.Units (U).Y;
            begin
               Found_City (U);
               C2 := City_At (X, Y);
            end;
         end if;
      end loop;
   end if;
   Check (C2 /= No_City, "enemy city exists");

   Put_Line ("Pollution");
   declare
      TX, TY : Integer;
      Y0, Y1 : Yield;
      S      : Unit_Id;
   begin
      Check (Free_Land (CX, CY, 1, TX, TY), "tile next to the city");
      G.Map (TX, TY).Terrain := Grassland;
      G.Map (TX, TY).Special := True;
      Y0 := Tile_Yield (TX, TY, Human, C1);
      G.Map (TX, TY).Pollution := True;
      Y1 := Tile_Yield (TX, TY, Human, C1);
      Check (Y1.Food + Y1.Shields + Y1.Trade < Y0.Food + Y0.Shields
             + Y0.Trade, "polluted tile yields less");
      S := Create_Unit (Human, Settlers, TX, TY);
      Check (Can_Work (S, Clean_Up), "settlers can clean up");
      Start_Work (S, Clean_Up);
      Check (G.Units (S).Order = Clean_Up, "clean-up started");
      for I in 1 .. 4 loop
         Begin_Turn (Human);
      end loop;
      Check (not G.Map (TX, TY).Pollution, "pollution cleaned");
      Kill_Unit (S);
   end;

   Put_Line ("Global warming");
   declare
      N      : Natural := 0;
      Before : constant Natural := G.Warmings;
   begin
      for Y in 0 .. Map_H - 1 loop
         for X in 0 .. Map_W - 1 loop
            if N < 40 and then Is_Land (X, Y) and then G.Map (X, Y).City = No_City
            then
               G.Map (X, Y).Pollution := True;
               N := N + 1;
            end if;
         end loop;
      end loop;
      Check (Warming_Trend > 0, "warming trend rises with 40 polluted tiles");
      for I in 1 .. 60 loop
         End_Round;
         exit when G.Warmings > Before;
      end loop;
      Check (G.Warmings = Before + 1, "climate changed");
      Check (G.Warming < 100, "meter reset");
      for Y in 0 .. Map_H - 1 loop
         for X in 0 .. Map_W - 1 loop
            G.Map (X, Y).Pollution := False;
         end loop;
      end loop;
      Check (Warming_Trend < 0, "meter falls on a clean planet");
   end;

   Put_Line ("Aircraft fuel");
   declare
      F, B, F2 : Unit_Id;
      X1, Y1, X2, Y2 : Integer;
      R : Move_Result;
   begin
      Check (Free_Land (CX, CY, 1, X1, Y1), "first hop");
      Check (Free_Land (CX, CY, 2, X2, Y2), "second hop");
      F := Create_Unit (Human, Fighter, CX, CY);
      R := Move (F, X1, Y1);
      Check (R = Moved, "fighter takes off");
      Begin_Turn (Human);
      Check (not G.Units (F).Alive, "fighter away from base crashes");

      B := Create_Unit (Human, Bomber, CX, CY);
      R := Move (B, X1, Y1);
      Begin_Turn (Human);
      Check (G.Units (B).Alive and then G.Units (B).Fuel_Used = 1,
             "bomber survives one night out");
      Begin_Turn (Human);
      Check (not G.Units (B).Alive, "bomber crashes on the second");

      F2 := Create_Unit (Human, Fighter, CX, CY);
      R := Move (F2, X1, Y1);
      R := Move (F2, CX, CY);
      Check (R = Moved, "fighter lands");
      Begin_Turn (Human);
      Check (G.Units (F2).Alive and then G.Units (F2).Fuel_Used = 0,
             "fighter refuels at home");
      Kill_Unit (F2);
   end;

   Put_Line ("Carriers");
   declare
      OX, OY : Integer := -1;
      Car, F : Unit_Id;
      R : Move_Result;
   begin
      Search :
      for Y in 2 .. Map_H - 3 loop
         for X in 0 .. Map_W - 1 loop
            if G.Map (X, Y).Terrain = Ocean
              and then G.Map (Wrap_X (X + 1), Y).Terrain = Ocean
              and then G.Map (Wrap_X (X + 2), Y).Terrain = Ocean
              and then G.Map (X, Y).Units = No_Unit
              and then G.Map (Wrap_X (X + 1), Y).Units = No_Unit
              and then G.Map (Wrap_X (X + 2), Y).Units = No_Unit
            then
               OX := X;
               OY := Y;
               exit Search;
            end if;
         end loop;
      end loop Search;
      Check (OX >= 0, "open sea found");
      Car := Create_Unit (Human, Carrier, OX, OY);
      F := Create_Unit (Human, Fighter, Wrap_X (OX + 1), OY);
      Check (Free_Ship_At (Human, OX, OY) = No_Unit,
             "carrier does not take land units");
      R := Move (F, OX, OY);
      Check (R = Moved and then G.Units (F).Carried_By = Car,
             "fighter lands on carrier");
      R := Move (Car, Wrap_X (OX + 1), OY);
      Check (G.Units (F).X = G.Units (Car).X, "fighter sails with carrier");
      Begin_Turn (Human);
      Begin_Turn (Human);
      Check (G.Units (F).Alive and then At_Base (F), "fighter safe aboard");
      Kill_Unit (Car);
      Check (not G.Units (F).Alive, "aircraft sink with their carrier");
   end;

   Put_Line ("Air combat");
   declare
      LX, LY, AX, AY : Integer := -1;
      Enemy_B, W, F : Unit_Id;
   begin
      --  an enemy bomber in flight over open land, a human warrior beside it
      Field :
      for Y in 1 .. Map_H - 2 loop
         for X in 0 .. Map_W - 1 loop
            if Is_Land (X, Y) and then G.Map (X, Y).City = No_City
              and then G.Map (X, Y).Units = No_Unit
              and then Is_Land (X + 1, Y)
              and then G.Map (Wrap_X (X + 1), Y).City = No_City
              and then G.Map (Wrap_X (X + 1), Y).Units = No_Unit
              and then Dist (X, Y, CX, CY) > 4
              and then Dist (X, Y, G.Cities (C2).X, G.Cities (C2).Y) > 4
            then
               LX := X;
               LY := Y;
               AX := Wrap_X (X + 1);
               AY := Y;
               exit Field;
            end if;
         end loop;
      end loop Field;
      Check (LX >= 0, "battlefield found");
      Declare_War (Human, 2);
      Enemy_B := Create_Unit (2, Bomber, LX, LY);
      W := Create_Unit (Human, Musketeers, AX, AY);
      Check (Aloft (LX, LY), "bomber is aloft");
      Check (not Can_Attack_Tile (W, LX, LY),
             "ground troops cannot attack aircraft");
      Kill_Unit (W);
      F := Create_Unit (Human, Fighter, AX, AY);
      Check (Can_Attack_Tile (F, LX, LY), "fighters can");
      Check (Win_Chance (F, Enemy_B) > 0.8, "fighter favoured vs bomber");
      Kill_Unit (F);
      Kill_Unit (Id (Enemy_B));
   end;

   Put_Line ("Nuclear weapons");
   declare
      N, Guard : Unit_Id;
      R : Move_Result;
      NX, NY : Integer;
      X2 : constant Integer := G.Cities (C2).X;
      Y2 : constant Integer := G.Cities (C2).Y;
      Att : constant Integer := G.Players (3).Attitude (Human);
   begin
      Check (not Can_Build_Unit (C1, Nuclear), "no nukes before Manhattan");
      G.Wonders (Manhattan_Project) := C1;
      G.Cities (C1).Buildings (Manhattan_Project) := True;
      Check (Can_Build_Unit (C1, Nuclear), "nukes after Manhattan");
      G.Cities (C2).Size := 8;
      Assign_Workers (C2);
      Check (Free_Land (X2, Y2, 1, NX, NY), "launch tile");
      Guard := Create_Unit (2, Musketeers, X2, Y2);
      G.Cities (C2).Buildings (SDI_Defense) := True;
      N := Create_Unit (Human, Nuclear, NX, NY);
      R := Move (N, X2, Y2);
      Check (R = Nuked and then not G.Units (N).Alive, "missile launched");
      Check (G.Cities (C2).Size = 8 and then G.Units (Guard).Alive
             and then G.Nukes_Used = 0, "SDI Defense shoots it down");
      G.Cities (C2).Buildings (SDI_Defense) := False;
      N := Create_Unit (Human, Nuclear, NX, NY);
      R := Move (N, X2, Y2);
      Check (R = Nuked, "second missile launched");
      Check (G.Nukes_Used = 1, "detonation counted");
      Check (G.Cities (C2).Alive and then G.Cities (C2).Size = 4,
             "city population halved");
      Check (not G.Units (Guard).Alive, "defenders destroyed");
      Check (G.Players (3).Attitude (Human) < Att,
             "bystanders are horrified");
   end;

   Put_Line ("Save and load");
   declare
      Path : constant String := Test_Paths.Temp_File ("modern_test.sav");
      Nukes : constant Natural := G.Nukes_Used;
      Warm  : constant Natural := G.Warmings;
   begin
      Check (Game_Flow.Save_Game (Path), "saved");
      G.Nukes_Used := 0;
      G.Warmings := 0;
      Check (Game_Flow.Load_Game (Path), "loaded");
      Check (G.Nukes_Used = Nukes and then G.Warmings = Warm,
             "modern state survives");
   end;

   Put_Line ("Play on");
   Logic.Ask_Human := null;
   for T in 1 .. 30 loop
      exit when G.Game_Over;
      Game_Flow.End_Human_Turn;
   end loop;
   Check (True, "30 more turns without errors");

   if Failures > 0 then
      Put_Line ("FAILED:" & Failures'Image);
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   else
      Put_Line ("all modern-age checks passed");
   end if;
end Modern_Main;
