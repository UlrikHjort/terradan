--  Headless simulation: every civilization is played by the AI.
with Ada.Text_IO; use Ada.Text_IO;
with Ada.Command_Line;
with Civ_Types; use Civ_Types;
with World; use World;
with Rules; use Rules;
with Logic;
with AI;
with Setup;

procedure Sim_Main is
   Turns : Natural := 300;
   Seed  : Integer := 12345;
   procedure Report is
   begin
      Put_Line ("== Turn" & G.Turn'Image & " (" & Year_String (G.Turn) & ")");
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
   Setup.New_Game (1, 5, 1, Seed);
   G.Players (Human).Is_Human := False;
   for T in 1 .. Turns loop
      for P in 1 .. G.Num_Players loop
         if G.Players (P).Alive then
            if G.Turn > 0 or else P > 1 then
               Logic.Begin_Turn (P);
            end if;
            AI.Play_Turn (P);
         end if;
      end loop;
      for P in 1 .. G.Num_Players loop
         Logic.Check_Player (P);
      end loop;
      G.Turn := G.Turn + 1;
      if G.Turn mod 50 = 0 then
         Report;
      end if;
   end loop;
   Report;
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
      Roads, Irr, Mines, Settl : Natural := 0;
   begin
      for X in 0 .. Map_W - 1 loop
         for Y in 0 .. Map_H - 1 loop
            if G.Map (X, Y).Road and then G.Map (X, Y).City = No_City then Roads := Roads + 1; end if;
            if G.Map (X, Y).Irrigation then Irr := Irr + 1; end if;
            if G.Map (X, Y).Mine then Mines := Mines + 1; end if;
         end loop;
      end loop;
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Kind = Settlers then Settl := Settl + 1; end if;
      end loop;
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
   end;
   for M in reverse 1 .. Natural'Min (40, Message_Count) loop
      Put_Line (Get_Message (M));
   end loop;
end Sim_Main;
