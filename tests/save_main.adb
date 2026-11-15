--  Save/load round trip: play, save, load, save again; files must match.
with Ada.Text_IO; use Ada.Text_IO;
with Civ_Types; use Civ_Types;
with World; use World;
with Logic;
with AI;
with Setup;
with Game_Flow;
with Test_Paths;

procedure Save_Main is
   Opt : Setup.Game_Options;
   A   : constant String := Test_Paths.Temp_File ("rt_a.sav");
   B   : constant String := Test_Paths.Temp_File ("rt_b.sav");
   Turn_Before : Natural;
   W_Before : Integer;
begin
   Opt.Seed := 99;
   Opt.Size := Setup.Large;
   Setup.New_Game (Opt);
   G.Players (Human).Is_Human := False;
   for T in 1 .. 80 loop
      for P in 1 .. G.Num_Players loop
         if G.Players (P).Alive then
            if G.Turn > 0 or else P > 1 then
               Logic.Begin_Turn (P);
            end if;
            AI.Play_Turn (P);
         end if;
      end loop;
      G.Turn := G.Turn + 1;
   end loop;
   Turn_Before := G.Turn;
   W_Before := Map_W;
   Put_Line ("save A: " & Boolean'Image (Game_Flow.Save_Game (A)));
   Setup.New_Game (1, 2, 0, 5);           --  scramble state (normal size)
   Put_Line ("load A: " & Boolean'Image (Game_Flow.Load_Game (A)));
   Put_Line ("turn restored: " & Boolean'Image (G.Turn = Turn_Before)
             & "  map width restored: " & Boolean'Image (Map_W = W_Before)
             & Map_W'Image);
   Put_Line ("save B: " & Boolean'Image (Game_Flow.Save_Game (B)));
   Put_Line ("load garbage: " & Boolean'Image (Game_Flow.Load_Game ("/etc/hostname")));
end Save_Main;
