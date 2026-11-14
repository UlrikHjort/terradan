--  Offscreen render of the map after some AI turns, to a PNG.
with Ada.Command_Line;
with Glib; use Glib;
with Cairo; use Cairo;
with Cairo.Image_Surface; use Cairo.Image_Surface;
with Cairo.Png;
with Cairo.Surface;
with Civ_Types; use Civ_Types;
with World; use World;
with Logic;
with AI;
with Setup;
with Render;

procedure Render_Main is
   Turns : constant Natural := Natural'Value (Ada.Command_Line.Argument (1));
   Ts    : constant Natural := Natural'Value (Ada.Command_Line.Argument (2));
   CX    : Integer := 0;
   CY    : Integer := 0;
   Cols  : constant := 36;
   Rows  : constant := 22;
   Full  : constant Boolean := Ada.Command_Line.Argument (3) = "full";
begin
   Setup.New_Game (1, 5, 1, 77);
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
      G.Turn := G.Turn + 1;
   end loop;
   if Capital (Human) /= No_City then
      CX := G.Cities (Capital (Human)).X;
      CY := G.Cities (Capital (Human)).Y;
   end if;
   declare
      W  : constant Integer := (if Full then Map_W else Cols) * Ts;
      H  : constant Integer := (if Full then Map_H else Rows) * Ts;
      S  : constant Cairo_Surface := Create (Cairo_Format_ARGB32, Gint (W), Gint (H));
      Cr : constant Cairo_Context := Create (S);
      St : Cairo_Status;
      pragma Unreferenced (St);
      T  : constant Gdouble := Gdouble (Ts);
      procedure Each (Pass : Natural) is
      begin
         for SY in 0 .. (if Full then Map_H else Rows) - 1 loop
            for SX in 0 .. (if Full then Map_W else Cols) - 1 loop
               declare
                  X : constant Integer := (if Full then SX else Wrap_X (CX - Cols / 2 + SX));
                  Y : constant Integer := (if Full then SY else CY - Rows / 2 + SY);
                  Px : constant Gdouble := Gdouble (SX) * T;
                  Py : constant Gdouble := Gdouble (SY) * T;
               begin
                  if On_Map (Y) and then (Full or else Explored (Human, X, Y)) then
                     if Pass = 1 then
                        Render.Draw_Terrain (Cr, Px, Py, T, X, Y);
                        if G.Map (X, Y).City /= No_City then
                           Render.Draw_City (Cr, Px, Py, T, G.Map (X, Y).City,
                                             G.Map (X, Y).Units /= No_Unit);
                        elsif G.Map (X, Y).Units /= No_Unit then
                           Render.Draw_Unit (Cr, Px, Py, T, G.Map (X, Y).Units,
                                             Units_On (X, Y) > 1);
                        end if;
                        if not Full and then not Visible (Human, X, Y) then
                           Render.Draw_Fog (Cr, Px, Py, T);
                        end if;
                     elsif G.Map (X, Y).City /= No_City then
                        Render.Draw_City_Name (Cr, Px, Py, T, G.Map (X, Y).City);
                     end if;
                  end if;
               end;
            end loop;
         end loop;
      end Each;
   begin
      Render.Set_RGB (Cr, 0.0, 0.0, 0.0);
      Paint (Cr);
      Each (1);
      Each (2);
      St := Cairo.Png.Write_To_Png (S, Ada.Command_Line.Argument (4));
      Destroy (Cr);
      Cairo.Surface.Destroy (S);
   end;
end Render_Main;
