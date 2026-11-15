-- ***************************************************************************
--                           Ada Empires - Sim_Main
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

--  Headless simulation: every civilization is played by the AI.
with Ada.Text_IO; use Ada.Text_IO;
with Ada.Command_Line;
with Civ_Types; use Civ_Types;
with World; use World;
with Rules; use Rules;
with Logic;
with AI;
with Setup;
with Barbarians;
with Game_Flow;

procedure Sim_Main is
   Turns : Natural := 300;
   Seed  : Integer := 12345;
   Flight_Seen : Boolean := False;
   procedure Report is
   begin
      Put_Line ("== Turn" & G.Turn'Image & " (" & Year_String (G.Turn) & ")"
        & " polluted" & Logic.Polluted_Tiles'Image & " warming" & G.Warming'Image
        & " warmings" & G.Warmings'Image & " nukes" & G.Nukes_Used'Image);
      for P in 1 .. G.Num_Players loop
         if G.Players (P).Alive then
            Put_Line ("  " & Civ_Name (P) & ": cities" & City_Count (P)'Image
              & " pop" & Total_Citizens (P)'Image
              & " units" & Unit_Count (P)'Image
              & " techs" & Known_Count (P)'Image
              & " gold" & G.Players (P).Gold'Image
              & " gov " & Img (Gov_Table (G.Players (P).Gov).Name)
              & " str" & Logic.Strength (P)'Image
              & " score" & Logic.Score (P)'Image);
         else
            Put_Line ("  " & Civ_Name (P) & ": DEAD");
         end if;
      end loop;
   end Report;
begin
   if Ada.Command_Line.Argument_Count >= 1 then
      Turns := Natural'Value (Ada.Command_Line.Argument (1));
   end if;
   if Ada.Command_Line.Argument_Count >= 2 then
      Seed := Integer'Value (Ada.Command_Line.Argument (2));
   end if;
   declare
      Opt : Setup.Game_Options;
   begin
      Opt.Num_AI := 5;
      Opt.Seed := Seed;
      Opt.Barbarians := True;
      if Ada.Command_Line.Argument_Count >= 3 then
         Opt.Style := Setup.Map_Style'Value (Ada.Command_Line.Argument (3));
      end if;
      if Ada.Command_Line.Argument_Count >= 4 then
         Opt.Size := Setup.Map_Size'Value (Ada.Command_Line.Argument (4));
      end if;
      Setup.New_Game (Opt);
   end;
   G.Players (Human).Is_Human := False;
   for T in 1 .. Turns loop
      exit when G.Space_Winner /= No_Player;
      if not Flight_Seen then
         for P in 1 .. G.Num_Players loop
            if G.Players (P).Alive and then Has_Tech (P, Space_Flight) and then not Flight_Seen then
               Flight_Seen := True;
               Put_Line ("first Space Flight: " & Civ_Name (P) & " turn" & G.Turn'Image);
            end if;
         end loop;
      end if;
      for P in 1 .. G.Num_Players loop
         if G.Players (P).Alive then
            if G.Turn > 0 or else P > 1 then
               Logic.Begin_Turn (P);
            end if;
            AI.Play_Turn (P);
         end if;
      end loop;
      if G.Barbarians and then G.Players (Barbarian).Alive then
         Logic.Begin_Turn (Barbarian);
         Barbarians.Play_Turn;
      end if;
      for P in 1 .. G.Num_Players loop
         Logic.Check_Player (P);
      end loop;
      Game_Flow.Record_History;
      Logic.End_Round;
      G.Turn := G.Turn + 1;
      if G.Turn mod 50 = 0 then
         Report;
      end if;
      if G.Turn mod 25 = 0 and then Ada.Command_Line.Argument_Count >= 5 then
         for P in 1 .. G.Num_Players loop
            declare
               Att, Near2, Near1, Waiting : Natural := 0;
            begin
               for U in Unit_Index loop
                  if G.Units (U).Alive and then G.Units (U).Owner = P and then G.Units (U).Job = Task_Attack then
                     Att := Att + 1;
                     if City_At (G.Units (U).Target_X, G.Units (U).Target_Y) /= No_City
                       and then G.Cities (City_At (G.Units (U).Target_X, G.Units (U).Target_Y)).Owner /= P then
                        if Dist (G.Units (U).X, G.Units (U).Y, G.Units (U).Target_X, G.Units (U).Target_Y) <= 1 then Near1 := Near1 + 1;
                        elsif Dist (G.Units (U).X, G.Units (U).Y, G.Units (U).Target_X, G.Units (U).Target_Y) <= 2 then Near2 := Near2 + 1; end if;
                        if G.Units (U).Wait_Turns > 0 then Waiting := Waiting + 1; end if;
                     end if;
                  end if;
               end loop;
               if Att > 0 then
                  Put_Line ("  army T" & G.Turn'Image & " " & Civ_Name (P) & " attackers" & Att'Image
                    & " at-1" & Near1'Image & " at-2" & Near2'Image & " waiting" & Waiting'Image
                   );
               end if;
            end;
         end loop;
      end if;
      if G.Turn mod 25 = 0 and then Ada.Command_Line.Argument_Count = 99 then
         for U in Unit_Index loop
            if G.Units (U).Alive and then Is_Ship (U) then
               Put_Line ("  ship " & Civ_Name (G.Units (U).Owner) & " " & Unit_Name (U)
                 & " at" & G.Units (U).X'Image & G.Units (U).Y'Image
                 & " order " & G.Units (U).Order'Image & " job " & G.Units (U).Job'Image
                 & " cargo" & Cargo_Count (U)'Image & " wait" & G.Units (U).Wait_Turns'Image
                 & " incity " & Boolean'Image (City_At (G.Units (U).X, G.Units (U).Y) /= No_City));
            end if;
         end loop;
      end if;
   end loop;
   Report;
   declare
      Routes : Natural := 0;
   begin
      for C in City_Index loop
         if G.Cities (C).Alive then Routes := Routes + Logic.Route_Count (C); end if;
      end loop;
      Put_Line ("trade routes" & Routes'Image & " space winner" & G.Space_Winner'Image
        & " game over " & G.Game_Over'Image);
   end;
   Put_Line ("combat: attacks" & Logic.Stat_Attacks'Image & " won"
     & Logic.Stat_Attack_Wins'Image & " city captures" & Logic.Stat_Captures'Image
     & " war declarations" & Logic.Stat_Wars'Image);
   declare
      Air, Modern : Natural := 0;
   begin
      for U in Unit_Index loop
         if G.Units (U).Alive then
            if Is_Air (U) then Air := Air + 1; end if;
            if G.Units (U).Kind in Armor | Mech_Inf | Battleship | Carrier then
               Modern := Modern + 1;
            end if;
         end if;
      end loop;
      Put_Line ("modern: polluted" & Logic.Polluted_Tiles'Image & " warming" & G.Warming'Image
        & " warmings" & G.Warmings'Image & " nukes" & G.Nukes_Used'Image
        & " aircraft" & Air'Image & " armor/mech/ships" & Modern'Image
        & " manhattan " & Boolean'Image (G.Wonders (Manhattan_Project) /= No_City));
   end;
   Put ("missions:");
   for A in Logic.Spy_Action loop
      Put (" " & Logic.Spy_Action'Image (A) & Logic.Stat_Missions (A)'Image);
   end loop;
   New_Line;
   Put_Line ("barbarian cities" & City_Count (Barbarian)'Image & " units" & Unit_Count (Barbarian)'Image);
   for C in City_Index loop
      if G.Cities (C).Alive and then G.Cities (C).Owner <= 2 then
         declare
            S : constant Logic.City_Stats := Logic.Compute (C);
            CR : City_Rec renames G.Cities (C);
            Units_Home : constant Natural := Supported_Count (C);
         begin
            Put_Line (Civ_Name (CR.Owner) & " " & City_Name (C) & " size" & CR.Size'Image
              & " food" & S.Food'Image & "/" & S.Food_Surplus'Image
              & " sh" & S.Shields'Image & "/" & S.Shield_Surplus'Image
              & " tr" & S.Trade'Image & " corr" & S.Corruption'Image & " sci" & S.Sci'Image
              & " tax" & S.Tax'Image & " ent" & CR.Entertainers'Image
              & " unh" & S.Unhappy'Image & " sup" & Units_Home'Image
              & " prod " & Logic.Prod_Name (CR.Prod));
         end;
      end if;
   end loop;
   declare
      Roads, Irr, Mines, Settl, Rails, Transports, Old : Natural := 0;
   begin
      for X in 0 .. Map_W - 1 loop
         for Y in 0 .. Map_H - 1 loop
            if G.Map (X, Y).Road and then G.Map (X, Y).City = No_City then Roads := Roads + 1; end if;
            if G.Map (X, Y).Irrigation then Irr := Irr + 1; end if;
            if G.Map (X, Y).Mine then Mines := Mines + 1; end if;
            if G.Map (X, Y).Railroad then Rails := Rails + 1; end if;
         end loop;
      end loop;
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Kind = Settlers then Settl := Settl + 1; end if;
      end loop;
      declare
         Ships, Conts : Natural := 0;
         Seen : array (0 .. Max_W * Max_H) of Boolean := (others => False);
      begin
         for U in Unit_Index loop
            if G.Units (U).Alive and then Is_Ship (U) then Ships := Ships + 1; end if;
         end loop;
         for C in City_Index loop
            if G.Cities (C).Alive and then G.Cities (C).Owner /= Barbarian
              and then not Seen (G.Map (G.Cities (C).X, G.Cities (C).Y).Continent) then
               Seen (G.Map (G.Cities (C).X, G.Cities (C).Y).Continent) := True;
               Conts := Conts + 1;
            end if;
         end loop;
         Put_Line ("ships" & Ships'Image & " continents settled" & Conts'Image);
         for P in 1 .. Barbarian loop
            declare
               Mine : array (0 .. Max_W * Max_H) of Boolean := (others => False);
               N, W : Natural := 0;
            begin
               for C in City_Index loop
                  if G.Cities (C).Alive and then G.Cities (C).Owner = P
                    and then not Mine (G.Map (G.Cities (C).X, G.Cities (C).Y).Continent) then
                     Mine (G.Map (G.Cities (C).X, G.Cities (C).Y).Continent) := True;
                     N := N + 1;
                  end if;
               end loop;
               for U in Unit_Index loop
                  if G.Units (U).Alive and then G.Units (U).Owner = P and then G.Units (U).Sea_Target then
                     W := W + 1;
                  end if;
               end loop;
               declare
                  Foreign : Natural := 0;
                  Home : Natural := 0;
                  Tr : Natural := 0;
                  Cap : constant City_Id := Capital (P);
               begin
                  if Cap /= No_City then Home := G.Map (G.Cities (Cap).X, G.Cities (Cap).Y).Continent; end if;
                  for X in 0 .. Map_W - 1 loop
                     for Y in 0 .. Map_H - 1 loop
                        if G.Map (X, Y).Terrain /= Ocean and then G.Map (X, Y).Continent /= Home
                          and then Explored (P, X, Y) then Foreign := Foreign + 1; end if;
                     end loop;
                  end loop;
                  for U in Unit_Index loop
                     if G.Units (U).Alive and then G.Units (U).Owner = P and then Is_Ship (U) then Tr := Tr + 1; end if;
                  end loop;
                  Put_Line ("   " & Civ_Name (P) & " continents" & N'Image & " sea-waiting" & W'Image
                    & " mapmaking " & Has_Tech (P, Map_Making)'Image & " nav " & Has_Tech (P, Navigation)'Image
                    & " ships" & Tr'Image & " foreign-explored" & Foreign'Image);
               end;
            end;
         end loop;
      end;
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Kind = Transport then Transports := Transports + 1; end if;
         if G.Units (U).Alive and then G.Units (U).Owner /= Barbarian
           and then Logic.Obsolete (G.Units (U).Owner, G.Units (U).Kind) then Old := Old + 1; end if;
      end loop;
      Put_Line ("railroads" & Rails'Image & " transports" & Transports'Image & " obsolete units" & Old'Image);
      Put_Line ("roads" & Roads'Image & " irr" & Irr'Image & " mines" & Mines'Image & " settlers" & Settl'Image);
   end;
   declare
      War_Count : Natural := 0;
   begin
      for P in 1 .. G.Num_Players loop
         for Q in 1 .. G.Num_Players loop
            if G.Players (P).Relations (Q) = War then
               War_Count := War_Count + 1;
            end if;
         end loop;
      end loop;
      Put_Line ("wars:" & Natural'Image (War_Count / 2));
      for P in 1 .. G.Num_Players loop
         declare
            Line : String (1 .. 80) := (others => ' ');
            Pos  : Positive := 1;
         begin
            for Q in 1 .. G.Num_Players loop
               declare
                  T : constant String :=
                    (case G.Players (P).Relations (Q) is
                       when War => "W", when Peace => "P", when Ceasefire => "C",
                       when No_Contact => "-") & Integer'Image (G.Players (P).Attitude (Q));
               begin
                  Line (Pos .. Pos + T'Length - 1) := T;
                  Pos := Pos + 9;
               end;
            end loop;
            Put_Line ("   rel " & Line);
         end;
      end loop;
   end;
   for M in reverse 1 .. Natural'Min (40, Message_Count) loop
      Put_Line (Get_Message (M));
   end loop;
end Sim_Main;
