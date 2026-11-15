-- ***************************************************************************
--                            Ada Empires - Render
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

--  Cairo drawing of map elements, shared by the main map and dialogs.

with Cairo;
with Glib; use Glib;
with Civ_Types; use Civ_Types;

package Render is

   procedure Set_RGB (Cr : Cairo.Cairo_Context; R, G, B : Float);
   procedure Set_Player_Color (Cr : Cairo.Cairo_Context; P : Player_Id);
   procedure Text_Centered
     (Cr : Cairo.Cairo_Context; Cx, Cy : Gdouble; S : String);
   procedure Text_Outlined
     (Cr : Cairo.Cairo_Context; Cx, Cy : Gdouble; S : String);

   procedure Draw_Terrain
     (Cr : Cairo.Cairo_Context; Px, Py, Ts : Gdouble; X, Y : Integer);
   procedure Draw_City
     (Cr : Cairo.Cairo_Context; Px, Py, Ts : Gdouble; C : City_Id;
      Occupied : Boolean);
   procedure Draw_City_Name
     (Cr : Cairo.Cairo_Context; Px, Py, Ts : Gdouble; C : City_Id);
   procedure Draw_Unit
     (Cr : Cairo.Cairo_Context; Px, Py, Ts : Gdouble; U : Unit_Id;
      Stacked : Boolean; Highlight : Boolean := False);
   procedure Draw_Fog (Cr : Cairo.Cairo_Context; Px, Py, Ts : Gdouble);

   function Terrain_Color (T : Terrain_Kind; R, G, B : out Float)
     return Boolean;

end Render;
