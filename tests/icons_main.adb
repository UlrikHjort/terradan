-- ***************************************************************************
--                          Ada Empires - Icons_Main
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

--  Renders every unit type for two players to a PNG.
with Ada.Command_Line;
with Glib; use Glib;
with Cairo; use Cairo;
with Cairo.Image_Surface; use Cairo.Image_Surface;
with Cairo.Png;
with Civ_Types; use Civ_Types;
with World; use World;
with Render;

procedure Icons_Main is
   Ts : constant := 56;
   N  : constant := Unit_Kind'Pos (Unit_Kind'Last) + 1;
   S  : constant Cairo_Surface := Create (Cairo_Format_ARGB32, Gint (N * Ts), Gint (3 * Ts));
   Cr : constant Cairo_Context := Create (S);
   St : Cairo_Status;
   pragma Unreferenced (St);
begin
   G.Map (0, 0).Terrain := Grassland;
   for P in 1 .. 3 loop
      for K in Unit_Kind loop
         declare
            Owner : constant Player_Index := (case P is when 1 => 1, when 2 => 2, when others => 7);
            U : constant Unit_Id := Create_Unit (Owner, K, 0, 0);
            X : constant Gdouble := Gdouble (Unit_Kind'Pos (K) * Ts);
            Y : constant Gdouble := Gdouble ((P - 1) * Ts);
         begin
            G.Map (0, 0).Terrain := (if K in Ship_Kind then Ocean else Grassland);
            Render.Draw_Terrain (Cr, X, Y, Gdouble (Ts), 0, 0);
            Render.Draw_Unit (Cr, X, Y, Gdouble (Ts), U, False);
            Kill_Unit (U);
         end;
      end loop;
   end loop;
   St := Cairo.Png.Write_To_Png (S, Ada.Command_Line.Argument (1));
end Icons_Main;
