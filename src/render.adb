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

with Ada.Numerics;
with Gtkada.Types;
with Rules; use Rules;
with World; use World;

package body Render is

   use Cairo;
   Pi : constant := Ada.Numerics.Pi;

   procedure Set_RGB (Cr : Cairo_Context; R, G, B : Float) is
   begin
      Set_Source_Rgb (Cr, Gdouble (R), Gdouble (G), Gdouble (B));
   end Set_RGB;

   procedure Set_Player_Color (Cr : Cairo_Context; P : Player_Id) is
   begin
      if P = No_Player then
         Set_RGB (Cr, 0.5, 0.5, 0.5);
      else
         Set_RGB (Cr, Player_Colors (P).R, Player_Colors (P).G,
                  Player_Colors (P).B);
      end if;
   end Set_Player_Color;

   function Is_Light (P : Player_Id) return Boolean is
   begin
      if P = No_Player then
         return True;
      end if;
      return 0.3 * Player_Colors (P).R + 0.59 * Player_Colors (P).G
        + 0.11 * Player_Colors (P).B > 0.55;
   end Is_Light;

   procedure Text_Centered (Cr : Cairo_Context; Cx, Cy : Gdouble; S : String)
   is
      E   : aliased Cairo_Text_Extents;
      Ptr : Gtkada.Types.Chars_Ptr := Gtkada.Types.New_String (S);
   begin
      Text_Extents (Cr, Ptr, E'Access);
      Gtkada.Types.Free (Ptr);
      Move_To (Cr, Cx - E.Width / 2.0 - E.X_Bearing,
               Cy - E.Height / 2.0 - E.Y_Bearing);
      Show_Text (Cr, S);
   end Text_Centered;

   procedure Text_Outlined (Cr : Cairo_Context; Cx, Cy : Gdouble; S : String)
   is
   begin
      Set_RGB (Cr, 0.0, 0.0, 0.0);
      for DX in -1 .. 1 loop
         for DY in -1 .. 1 loop
            if DX /= 0 or else DY /= 0 then
               Text_Centered (Cr, Cx + Gdouble (DX), Cy + Gdouble (DY), S);
            end if;
         end loop;
      end loop;
      Set_RGB (Cr, 1.0, 1.0, 1.0);
      Text_Centered (Cr, Cx, Cy, S);
   end Text_Outlined;

   function Terrain_Color (T : Terrain_Kind; R, G, B : out Float)
     return Boolean is
   begin
      case T is
         when Ocean     => R := 0.10; G := 0.25; B := 0.65;
         when Grassland => R := 0.30; G := 0.68; B := 0.20;
         when Plains    => R := 0.72; G := 0.68; B := 0.28;
         when Desert    => R := 0.92; G := 0.84; B := 0.52;
         when Tundra    => R := 0.60; G := 0.65; B := 0.57;
         when Arctic    => R := 0.93; G := 0.95; B := 0.98;
         when Forest    => R := 0.16; G := 0.50; B := 0.16;
         when Jungle    => R := 0.12; G := 0.55; B := 0.28;
         when Swamp     => R := 0.36; G := 0.50; B := 0.40;
         when Hills     => R := 0.56; G := 0.62; B := 0.30;
         when Mountains => R := 0.56; G := 0.52; B := 0.46;
      end case;
      return True;
   end Terrain_Color;

   procedure Tri (Cr : Cairo_Context; X1, Y1, X2, Y2, X3, Y3 : Gdouble) is
   begin
      Move_To (Cr, X1, Y1);
      Line_To (Cr, X2, Y2);
      Line_To (Cr, X3, Y3);
      Close_Path (Cr);
   end Tri;

   function Has_Rail (X, Y : Integer) return Boolean is
   begin
      return On_Map (Y) and then G.Map (Wrap_X (X), Y).Railroad;
   end Has_Rail;

   function Has_Road (X, Y : Integer) return Boolean is
   begin
      return On_Map (Y)
        and then (G.Map (Wrap_X (X), Y).Road
                  or else G.Map (Wrap_X (X), Y).City /= No_City);
   end Has_Road;

   procedure Draw_Terrain
     (Cr : Cairo_Context; Px, Py, Ts : Gdouble; X, Y : Integer)
   is
      T  : Tile_Rec renames G.Map (Wrap_X (X), Y);
      R, Gr, B : Float;
      Ok : constant Boolean := Terrain_Color (T.Terrain, R, Gr, B);
      pragma Unreferenced (Ok);

      function Hx (F : Float) return Gdouble is
      begin
         return Px + Ts * Gdouble (F);
      end Hx;
      function Hy (F : Float) return Gdouble is
      begin
         return Py + Ts * Gdouble (F);
      end Hy;
      Cx : constant Gdouble := Px + Ts / 2.0;
      Cy : constant Gdouble := Py + Ts / 2.0;
   begin
      if T.Terrain = Ocean and then Next_To_Land (X, Y) then
         R := 0.18; Gr := 0.40; B := 0.80;
      end if;
      Set_RGB (Cr, R, Gr, B);
      Rectangle (Cr, Px, Py, Ts + 0.5, Ts + 0.5);
      Fill (Cr);

      case T.Terrain is
         when Forest =>
            Set_RGB (Cr, 0.04, 0.30, 0.07);
            Tri (Cr, Hx (0.25), Hy (0.18), Hx (0.10),
                 Hy (0.52), Hx (0.40), Hy (0.52));
            Fill (Cr);
            Tri (Cr, Hx (0.68), Hy (0.12), Hx (0.52), Hy (0.48),
                 Hx (0.84), Hy (0.48));
            Fill (Cr);
            Tri (Cr, Hx (0.47), Hy (0.45), Hx (0.30), Hy (0.85),
                 Hx (0.64), Hy (0.85));
            Fill (Cr);
         when Jungle =>
            Set_RGB (Cr, 0.04, 0.36, 0.12);
            Arc (Cr, Hx (0.28), Hy (0.32), Ts * 0.16, 0.0, 2.0 * Pi);
            Fill (Cr);
            Arc (Cr, Hx (0.70), Hy (0.40), Ts * 0.18, 0.0, 2.0 * Pi);
            Fill (Cr);
            Arc (Cr, Hx (0.42), Hy (0.72), Ts * 0.17, 0.0, 2.0 * Pi);
            Fill (Cr);
         when Swamp =>
            Set_RGB (Cr, 0.22, 0.42, 0.62);
            Set_Line_Width (Cr, Ts / 14.0);
            for I in 0 .. 2 loop
               Move_To (Cr, Hx (0.15 + 0.1 * Float (I)),
                        Hy (0.3 + 0.25 * Float (I)));
               Line_To (Cr, Hx (0.55 + 0.1 * Float (I)),
                        Hy (0.3 + 0.25 * Float (I)));
               Stroke (Cr);
            end loop;
            Set_RGB (Cr, 0.15, 0.35, 0.15);
            Move_To (Cr, Hx (0.75), Hy (0.25));
            Line_To (Cr, Hx (0.75), Hy (0.55));
            Move_To (Cr, Hx (0.82), Hy (0.3));
            Line_To (Cr, Hx (0.82), Hy (0.55));
            Stroke (Cr);
         when Hills =>
            Set_RGB (Cr, 0.36, 0.38, 0.14);
            Set_Line_Width (Cr, Ts / 12.0);
            Arc (Cr, Hx (0.32), Hy (0.68), Ts * 0.22, Pi, 2.0 * Pi);
            Stroke (Cr);
            Arc (Cr, Hx (0.68), Hy (0.55), Ts * 0.24, Pi, 2.0 * Pi);
            Stroke (Cr);
         when Mountains =>
            Set_RGB (Cr, 0.38, 0.34, 0.30);
            Tri (Cr, Hx (0.05), Hy (0.9), Hx (0.32), Hy (0.35),
                 Hx (0.58), Hy (0.9));
            Fill (Cr);
            Tri (Cr, Hx (0.25), Hy (0.9), Hx (0.6), Hy (0.1),
                 Hx (0.95), Hy (0.9));
            Fill (Cr);
            Set_RGB (Cr, 1.0, 1.0, 1.0);
            Tri (Cr, Hx (0.51), Hy (0.3), Hx (0.6), Hy (0.1),
                 Hx (0.69), Hy (0.3));
            Fill (Cr);
         when Desert =>
            Set_RGB (Cr, 0.75, 0.62, 0.35);
            for I in 0 .. 4 loop
               Arc (Cr, Hx (0.15 + 0.17 * Float (I)),
                    Hy (0.3 + 0.12 * Float (I mod 3)), Ts * 0.03,
                    0.0, 2.0 * Pi);
               Fill (Cr);
            end loop;
         when Tundra =>
            Set_RGB (Cr, 0.85, 0.88, 0.85);
            for I in 0 .. 3 loop
               Rectangle (Cr, Hx (0.15 + 0.2 * Float (I)),
                          Hy (0.25 + 0.15 * Float (I mod 2)),
                          Ts * 0.08, Ts * 0.04);
               Fill (Cr);
            end loop;
         when Arctic =>
            Set_RGB (Cr, 0.70, 0.80, 0.92);
            Set_Line_Width (Cr, 1.0);
            Move_To (Cr, Hx (0.1), Hy (0.4));
            Line_To (Cr, Hx (0.5), Hy (0.4));
            Move_To (Cr, Hx (0.45), Hy (0.7));
            Line_To (Cr, Hx (0.9), Hy (0.7));
            Stroke (Cr);
         when Grassland =>
            Set_RGB (Cr, 0.22, 0.56, 0.14);
            Set_Line_Width (Cr, 1.0);
            Move_To (Cr, Hx (0.25), Hy (0.4));
            Line_To (Cr, Hx (0.28), Hy (0.3));
            Move_To (Cr, Hx (0.65), Hy (0.7));
            Line_To (Cr, Hx (0.68), Hy (0.6));
            Stroke (Cr);
         when others =>
            null;
      end case;

      --  river
      if T.River then
         declare
            Any : Boolean := False;
            DXs : constant array (1 .. 4) of Integer := (0, 0, -1, 1);
            DYs : constant array (1 .. 4) of Integer := (-1, 1, 0, 0);
         begin
            Set_RGB (Cr, 0.20, 0.45, 0.95);
            Set_Line_Width (Cr, Ts / 9.0);
            for D in 1 .. 4 loop
               if On_Map (Y + DYs (D)) then
                  declare
                     N : Tile_Rec renames
                       G.Map (Wrap_X (X + DXs (D)), Y + DYs (D));
                  begin
                     if N.River or else N.Terrain = Ocean then
                        Move_To (Cr, Cx, Cy);
                        Line_To (Cr, Cx + Gdouble (DXs (D)) * Ts / 2.0,
                                 Cy + Gdouble (DYs (D)) * Ts / 2.0);
                        Stroke (Cr);
                        Any := True;
                     end if;
                  end;
               end if;
            end loop;
            if not Any then
               Move_To (Cr, Hx (0.2), Hy (0.5));
               Curve_To (Cr, Hx (0.4), Hy (0.3), Hx (0.6), Hy (0.7),
                         Hx (0.8), Hy (0.5));
               Stroke (Cr);
            end if;
         end;
      end if;

      --  irrigation
      if T.Irrigation then
         Set_RGB (Cr, 0.45, 0.75, 1.0);
         Set_Line_Width (Cr, 1.2);
         for I in 0 .. 2 loop
            Move_To (Cr, Hx (0.12), Hy (0.25 + 0.25 * Float (I)));
            Line_To (Cr, Hx (0.38), Hy (0.25 + 0.25 * Float (I)));
            Move_To (Cr, Hx (0.62), Hy (0.25 + 0.25 * Float (I)));
            Line_To (Cr, Hx (0.88), Hy (0.25 + 0.25 * Float (I)));
         end loop;
         Stroke (Cr);
      end if;

      --  mine
      if T.Mine then
         Set_RGB (Cr, 0.1, 0.1, 0.1);
         Rectangle (Cr, Hx (0.38), Hy (0.68), Ts * 0.24, Ts * 0.2);
         Fill (Cr);
         Set_RGB (Cr, 0.8, 0.8, 0.8);
         Set_Line_Width (Cr, 1.5);
         Move_To (Cr, Hx (0.3), Hy (0.62));
         Line_To (Cr, Hx (0.7), Hy (0.62));
         Stroke (Cr);
      end if;

      --  railroad: dark track with sleepers, drawn instead of the road
      if T.Railroad and then T.City = No_City then
         declare
            Any : Boolean := False;
         begin
            for D in 1 .. 8 loop
               if On_Map (Y + Dir_DY (D)) then
                  declare
                     N : Tile_Rec renames
                       G.Map (Wrap_X (X + Dir_DX (D)), Y + Dir_DY (D));
                     Diag : constant Boolean :=
                       Dir_DX (D) /= 0 and then Dir_DY (D) /= 0;
                     EX : constant Gdouble :=
                       Cx + Gdouble (Dir_DX (D)) * Ts / 2.0;
                     EY : constant Gdouble :=
                       Cy + Gdouble (Dir_DY (D)) * Ts / 2.0;
                  begin
                     if N.Railroad
                       and then not (Diag
                                     and then (Has_Rail (X + Dir_DX (D), Y)
                                               or else Has_Rail
                                                 (X, Y + Dir_DY (D))))
                     then
                        Set_RGB (Cr, 0.15, 0.15, 0.15);
                        Set_Line_Width (Cr, Ts / 9.0);
                        Move_To (Cr, Cx, Cy);
                        Line_To (Cr, EX, EY);
                        Stroke (Cr);
                        Set_RGB (Cr, 0.55, 0.55, 0.55);
                        Set_Line_Width (Cr, Ts / 30.0 + 0.5);
                        Move_To (Cr, Cx, Cy);
                        Line_To (Cr, EX, EY);
                        Stroke (Cr);
                        Any := True;
                     end if;
                  end;
               end if;
            end loop;
            if not Any then
               Set_RGB (Cr, 0.15, 0.15, 0.15);
               Rectangle (Cr, Cx - Ts * 0.1, Cy - Ts * 0.1, Ts * 0.2,
                          Ts * 0.2);
               Fill (Cr);
            end if;
         end;
      end if;

      --  road
      if T.Road and then not T.Railroad and then T.City = No_City then
         declare
            Any : Boolean := False;
         begin
            Set_RGB (Cr, 0.50, 0.32, 0.12);
            Set_Line_Width (Cr, Ts / 14.0);
            for D in 1 .. 8 loop
               if On_Map (Y + Dir_DY (D)) then
                  declare
                     N : Tile_Rec renames
                       G.Map (Wrap_X (X + Dir_DX (D)), Y + Dir_DY (D));
                     Diag : constant Boolean :=
                       Dir_DX (D) /= 0 and then Dir_DY (D) /= 0;
                  begin
                     if (N.Road or else N.City /= No_City)
                       and then not (Diag
                                     and then (Has_Road (X + Dir_DX (D), Y)
                                               or else Has_Road
                                                 (X, Y + Dir_DY (D))))
                     then
                        Move_To (Cr, Cx, Cy);
                        Line_To (Cr, Cx + Gdouble (Dir_DX (D)) * Ts / 2.0,
                                 Cy + Gdouble (Dir_DY (D)) * Ts / 2.0);
                        Stroke (Cr);
                        Any := True;
                     end if;
                  end;
               end if;
            end loop;
            if not Any then
               Arc (Cr, Cx, Cy, Ts * 0.08, 0.0, 2.0 * Pi);
               Fill (Cr);
            end if;
         end;
      end if;

      --  special resource
      if T.Special then
         Set_RGB (Cr, 1.0, 0.85, 0.1);
         Arc (Cr, Hx (0.82), Hy (0.18), Ts * 0.09, 0.0, 2.0 * Pi);
         Fill_Preserve (Cr);
         Set_RGB (Cr, 0.3, 0.2, 0.0);
         Set_Line_Width (Cr, 1.0);
         Stroke (Cr);
      end if;

      --  hut
      if T.Hut then
         Set_RGB (Cr, 0.62, 0.42, 0.20);
         Rectangle (Cr, Hx (0.32), Hy (0.48), Ts * 0.36, Ts * 0.26);
         Fill (Cr);
         Set_RGB (Cr, 0.85, 0.70, 0.30);
         Tri (Cr, Hx (0.25), Hy (0.5), Hx (0.5), Hy (0.28), Hx (0.75),
              Hy (0.5));
         Fill (Cr);
         Set_RGB (Cr, 0.2, 0.1, 0.0);
         Rectangle (Cr, Hx (0.45), Hy (0.6), Ts * 0.1, Ts * 0.14);
         Fill (Cr);
      end if;

      --  pollution: dark smog blotches
      if T.Pollution then
         Set_Source_Rgba (Cr, 0.18, 0.14, 0.08, 0.75);
         Arc (Cr, Hx (0.3), Hy (0.35), Ts * 0.14, 0.0, 2.0 * Pi);
         Cairo.Fill (Cr);
         Arc (Cr, Hx (0.66), Hy (0.3), Ts * 0.11, 0.0, 2.0 * Pi);
         Cairo.Fill (Cr);
         Arc (Cr, Hx (0.52), Hy (0.68), Ts * 0.16, 0.0, 2.0 * Pi);
         Cairo.Fill (Cr);
         Set_Source_Rgba (Cr, 0.6, 0.55, 0.1, 0.9);
         Arc (Cr, Hx (0.52), Hy (0.68), Ts * 0.06, 0.0, 2.0 * Pi);
         Cairo.Fill (Cr);
      end if;
   end Draw_Terrain;

   procedure Draw_City
     (Cr : Cairo_Context; Px, Py, Ts : Gdouble; C : City_Id;
      Occupied : Boolean)
   is
      Cty : City_Rec renames G.Cities (C);
      I  : constant Gdouble := Ts * 0.1;
   begin
      if Has_Building (C, City_Walls) then
         Set_RGB (Cr, 0.55, 0.55, 0.55);
         Rectangle (Cr, Px + 1.0, Py + 1.0, Ts - 2.0, Ts - 2.0);
         Fill (Cr);
      end if;
      Set_Player_Color (Cr, Cty.Owner);
      Rectangle (Cr, Px + I, Py + I, Ts - 2.0 * I, Ts - 2.0 * I);
      Fill_Preserve (Cr);
      Set_RGB (Cr, 0.0, 0.0, 0.0);
      Set_Line_Width (Cr, (if Occupied then 3.0 else 1.5));
      Stroke (Cr);
      --  little houses
      Set_RGB (Cr, 0.0, 0.0, 0.0);
      Set_Line_Width (Cr, 1.0);
      Select_Font_Face (Cr, "Sans", Cairo_Font_Slant_Normal,
                        Cairo_Font_Weight_Bold);
      Set_Font_Size (Cr, Ts * 0.45);
      if Is_Light (Cty.Owner) then
         Set_RGB (Cr, 0.0, 0.0, 0.0);
      else
         Set_RGB (Cr, 1.0, 1.0, 1.0);
      end if;
      Text_Centered (Cr, Px + Ts / 2.0, Py + Ts / 2.0, Img (Cty.Size));
      if Cty.Buildings (Palace) then
         Set_RGB (Cr, 1.0, 0.85, 0.0);
         Arc (Cr, Px + I + Ts * 0.1, Py + I + Ts * 0.1, Ts * 0.07, 0.0,
              2.0 * Pi);
         Fill (Cr);
      end if;
      if Cty.Celebrating then
         Set_RGB (Cr, 1.0, 0.8, 0.0);
         Set_Line_Width (Cr, 2.0);
         Rectangle (Cr, Px + I - 2.0, Py + I - 2.0, Ts - 2.0 * I + 4.0,
                    Ts - 2.0 * I + 4.0);
         Stroke (Cr);
      end if;
      if Cty.Disorder then
         Set_RGB (Cr, 1.0, 0.0, 0.0);
         Set_Line_Width (Cr, 2.0);
         Move_To (Cr, Px + I, Py + I);
         Line_To (Cr, Px + Ts - I, Py + Ts - I);
         Stroke (Cr);
      end if;
   end Draw_City;

   procedure Draw_City_Name
     (Cr : Cairo_Context; Px, Py, Ts : Gdouble; C : City_Id) is
   begin
      Select_Font_Face (Cr, "Sans", Cairo_Font_Slant_Normal,
                        Cairo_Font_Weight_Bold);
      Set_Font_Size (Cr, Gdouble'Max (9.0, Ts * 0.32));
      Text_Outlined (Cr, Px + Ts / 2.0, Py + Ts * 1.12, City_Name (C));
   end Draw_City_Name;

   ------------------------------------------------------------------
   --  Unit pictograms, drawn in a box at (X0, Y0) of size W.
   ------------------------------------------------------------------
   procedure Draw_Icon
     (Cr : Cairo_Context; X0, Y0, W : Gdouble; K : Unit_Kind)
   is
      function X (F : Float) return Gdouble is (X0 + W * Gdouble (F));
      function Y (F : Float) return Gdouble is (Y0 + W * Gdouble (F));
      LW : constant Gdouble := Gdouble'Max (1.2, W * 0.07);

      procedure Line (X1, Y1, X2, Y2 : Float; Width : Gdouble := LW) is
      begin
         Set_Line_Width (Cr, Width);
         Move_To (Cr, X (X1), Y (Y1));
         Line_To (Cr, X (X2), Y (Y2));
         Stroke (Cr);
      end Line;

      procedure Disc (CX, CY, R : Float) is
      begin
         Arc (Cr, X (CX), Y (CY), W * Gdouble (R), 0.0, 2.0 * Pi);
         Fill (Cr);
      end Disc;

      procedure Ring (CX, CY, R : Float) is
      begin
         Set_Line_Width (Cr, LW);
         Arc (Cr, X (CX), Y (CY), W * Gdouble (R), 0.0, 2.0 * Pi);
         Stroke (Cr);
      end Ring;

      procedure Box (X1, Y1, X2, Y2 : Float) is
      begin
         Rectangle (Cr, X (X1), Y (Y1), X (X2) - X (X1), Y (Y2) - Y (Y1));
         Fill (Cr);
      end Box;

      procedure Poly3 (X1, Y1, X2, Y2, X3, Y3 : Float) is
      begin
         Tri (Cr, X (X1), Y (Y1), X (X2), Y (Y2), X (X3), Y (Y3));
         Fill (Cr);
      end Poly3;

      --  stick figure centred at CX
      procedure Person (CX : Float) is
      begin
         Disc (CX, 0.2, 0.09);
         Line (CX, 0.3, CX, 0.62);
         Line (CX, 0.62, CX - 0.11, 0.9);
         Line (CX, 0.62, CX + 0.11, 0.9);
         Line (CX - 0.13, 0.42, CX + 0.13, 0.42);
      end Person;

      procedure Horse (Rider : Boolean) is
      begin
         Box (0.18, 0.48, 0.72, 0.66);              --  body
         Line (0.70, 0.52, 0.84, 0.30, LW * 1.6);    --  neck
         Disc (0.86, 0.30, 0.07);                    --  head
         Line (0.22, 0.64, 0.20, 0.92);
         Line (0.34, 0.64, 0.36, 0.92);
         Line (0.58, 0.64, 0.56, 0.92);
         Line (0.68, 0.64, 0.70, 0.92);
         Line (0.18, 0.52, 0.08, 0.68);              --  tail
         if Rider then
            Disc (0.45, 0.18, 0.08);
            Line (0.45, 0.25, 0.45, 0.48, LW * 1.3);
         end if;
      end Horse;

      procedure Wheel (CX, CY, R : Float) is
      begin
         Ring (CX, CY, R);
         Disc (CX, CY, R * 0.3);
      end Wheel;

      procedure Hull (Low : Boolean) is
      begin
         Move_To (Cr, X (0.05), Y (0.62));
         Line_To (Cr, X (0.95), Y (0.62));
         Line_To (Cr, X (0.80), Y (0.85));
         Line_To (Cr, X (0.20), Y (0.85));
         Close_Path (Cr);
         Fill (Cr);
         if Low then
            Box (0.30, 0.52, 0.70, 0.62);
         end if;
      end Hull;

      procedure Mast (MX : Float; Square : Boolean) is
      begin
         Line (MX, 0.62, MX, 0.08);
         if Square then
            Box (MX - 0.14, 0.18, MX + 0.14, 0.45);
         else
            Poly3 (MX + 0.02, 0.1, MX + 0.02, 0.55, MX + 0.26, 0.55);
         end if;
      end Mast;
   begin
      Set_Line_Cap (Cr, Cairo_Line_Cap_Round);
      case K is
         when Settlers =>
            Box (0.18, 0.42, 0.82, 0.66);
            Set_Line_Width (Cr, LW);
            Arc (Cr, X (0.5), Y (0.44), W * 0.3, Pi, 2.0 * Pi);
            Stroke (Cr);
            Wheel (0.3, 0.76, 0.11);
            Wheel (0.7, 0.76, 0.11);
         when Explorer =>
            Person (0.42);
            Line (0.62, 0.3, 0.7, 0.9);
            Box (0.30, 0.08, 0.54, 0.12);
         when Caravan =>
            Box (0.25, 0.35, 0.55, 0.6);
            Box (0.5, 0.42, 0.8, 0.6);
            Line (0.1, 0.6, 0.9, 0.6);
            Wheel (0.32, 0.75, 0.1);
            Wheel (0.7, 0.75, 0.1);
         when Diplomat =>
            Person (0.38);
            Box (0.55, 0.5, 0.82, 0.68);              --  briefcase
            Line (0.62, 0.5, 0.62, 0.44);
            Line (0.75, 0.5, 0.75, 0.44);
         when Spy =>
            Person (0.45);
            Box (0.28, 0.08, 0.62, 0.13);             --  hat brim
            Box (0.35, 0.0, 0.55, 0.1);
            Poly3 (0.3, 0.34, 0.6, 0.34, 0.45, 0.75);  --  cloak
         when Warriors =>
            Person (0.4);
            Line (0.55, 0.42, 0.72, 0.18, LW * 1.4);
            Disc (0.74, 0.16, 0.08);
         when Phalanx =>
            Person (0.35);
            Disc (0.55, 0.5, 0.18);
            Line (0.78, 0.05, 0.78, 0.95);
         when Archers =>
            Person (0.38);
            Set_Line_Width (Cr, LW);
            Arc (Cr, X (0.55), Y (0.45), W * 0.3, -Pi / 2.2, Pi / 2.2);
            Stroke (Cr);
            Line (0.59, 0.17, 0.59, 0.73, LW * 0.6);
            Line (0.4, 0.45, 0.88, 0.45, LW * 0.8);
         when Horsemen =>
            Horse (Rider => True);
         when Legion =>
            Person (0.35);
            Box (0.5, 0.3, 0.72, 0.72);
            Line (0.2, 0.42, 0.12, 0.12, LW * 1.2);
         when Chariot =>
            Wheel (0.35, 0.68, 0.2);
            Box (0.2, 0.4, 0.55, 0.52);
            Line (0.55, 0.48, 0.9, 0.48);
            Disc (0.86, 0.3, 0.08);
            Line (0.84, 0.36, 0.84, 0.5);
         when Catapult =>
            Line (0.12, 0.72, 0.88, 0.72, LW * 1.4);
            Wheel (0.25, 0.8, 0.1);
            Wheel (0.75, 0.8, 0.1);
            Line (0.4, 0.7, 0.75, 0.18, LW * 1.3);
            Disc (0.77, 0.16, 0.09);
         when Pikemen =>
            Person (0.38);
            Line (0.15, 0.95, 0.85, 0.02, LW * 1.1);
            Box (0.5, 0.4, 0.64, 0.62);
         when Knights =>
            Horse (Rider => True);
            Line (0.3, 0.28, 0.98, 0.12, LW * 1.1);
         when Musketeers =>
            Person (0.38);
            Poly3 (0.24, 0.12, 0.52, 0.12, 0.38, 0.03);
            Line (0.45, 0.55, 0.88, 0.22, LW * 1.2);
         when Cannon =>
            Line (0.2, 0.62, 0.85, 0.38, LW * 2.6);
            Wheel (0.4, 0.72, 0.16);
         when Riflemen =>
            Person (0.38);
            Set_Line_Width (Cr, LW);
            Arc (Cr, X (0.38), Y (0.2), W * 0.12, Pi, 2.0 * Pi);
            Fill (Cr);
            Line (0.45, 0.6, 0.85, 0.12, LW * 1.1);
         when Artillery =>
            Line (0.1, 0.66, 0.92, 0.3, LW * 2.2);
            Wheel (0.32, 0.74, 0.14);
            Wheel (0.62, 0.74, 0.14);
         when Armor =>
            Box (0.12, 0.62, 0.88, 0.84);               --  tracks
            Box (0.18, 0.48, 0.82, 0.62);               --  hull
            Box (0.34, 0.34, 0.62, 0.48);               --  turret
            Line (0.6, 0.41, 0.95, 0.36, LW * 1.4);      --  gun
         when Mech_Inf =>
            Box (0.1, 0.42, 0.9, 0.7);
            Poly3 (0.1, 0.42, 0.3, 0.28, 0.3, 0.42);
            Box (0.3, 0.28, 0.7, 0.42);
            Wheel (0.25, 0.78, 0.1);
            Wheel (0.5, 0.78, 0.1);
            Wheel (0.75, 0.78, 0.1);
         when Trireme =>
            Hull (False);
            Mast (0.5, True);
            for I in 0 .. 3 loop
               Line (0.25 + 0.15 * Float (I), 0.8, 0.18 + 0.15 * Float (I),
                     0.97, LW * 0.7);
            end loop;
         when Caravel =>
            Hull (False);
            Mast (0.35, False);
            Mast (0.62, False);
         when Frigate =>
            Hull (False);
            Mast (0.28, True);
            Mast (0.52, True);
            Mast (0.76, True);
         when Ironclad =>
            Hull (True);
            Box (0.58, 0.28, 0.68, 0.52);
            Line (0.35, 0.56, 0.12, 0.5, LW * 1.4);
         when Destroyer =>
            Hull (True);
            Box (0.40, 0.30, 0.48, 0.52);
            Box (0.56, 0.30, 0.64, 0.52);
            Line (0.30, 0.56, 0.06, 0.50, LW * 1.2);
            Line (0.70, 0.56, 0.94, 0.50, LW * 1.2);
         when Transport =>
            Hull (False);
            Box (0.22, 0.36, 0.78, 0.62);
            Box (0.60, 0.20, 0.70, 0.36);
         when Battleship =>
            Hull (True);
            Box (0.44, 0.22, 0.56, 0.52);
            Box (0.18, 0.44, 0.34, 0.56);
            Box (0.66, 0.44, 0.82, 0.56);
            Line (0.2, 0.47, 0.02, 0.43, LW * 1.2);
            Line (0.8, 0.47, 0.98, 0.43, LW * 1.2);
         when Carrier =>
            Move_To (Cr, X (0.02), Y (0.5));
            Line_To (Cr, X (0.98), Y (0.5));
            Line_To (Cr, X (0.86), Y (0.82));
            Line_To (Cr, X (0.14), Y (0.82));
            Close_Path (Cr);
            Cairo.Fill (Cr);
            Box (0.68, 0.3, 0.8, 0.5);                  --  island
            Line (0.12, 0.44, 0.6, 0.44, LW * 0.6);     --  deck line
         when Fighter =>
            Poly3 (0.5, 0.05, 0.42, 0.85, 0.58, 0.85);  --  fuselage
            Poly3 (0.5, 0.35, 0.08, 0.62, 0.92, 0.62);  --  wings
            Poly3 (0.5, 0.72, 0.3, 0.92, 0.7, 0.92);    --  tail
         when Bomber =>
            Box (0.44, 0.08, 0.56, 0.9);
            Box (0.04, 0.4, 0.96, 0.54);
            Disc (0.22, 0.58, 0.05);
            Disc (0.36, 0.58, 0.05);
            Disc (0.64, 0.58, 0.05);
            Disc (0.78, 0.58, 0.05);
            Box (0.3, 0.82, 0.7, 0.9);
         when Nuclear =>
            Box (0.42, 0.25, 0.58, 0.82);
            Poly3 (0.42, 0.25, 0.58, 0.25, 0.5, 0.04);
            Poly3 (0.42, 0.66, 0.42, 0.88, 0.26, 0.9);
            Poly3 (0.58, 0.66, 0.58, 0.88, 0.74, 0.9);
      end case;
      Set_Line_Cap (Cr, Cairo_Line_Cap_Butt);
   end Draw_Icon;

   procedure Draw_Unit
     (Cr : Cairo_Context; Px, Py, Ts : Gdouble; U : Unit_Id;
      Stacked : Boolean; Highlight : Boolean := False)
   is
      UR  : Unit_Rec renames G.Units (U);
      I   : constant Gdouble := Ts * 0.14;
      W   : constant Gdouble := Ts - 2.0 * I;
      Max : constant Integer := Max_HP (UR.Kind);
      Letter : Character := ' ';
   begin
      if Stacked then
         Set_RGB (Cr, 0.15, 0.15, 0.15);
         Rectangle (Cr, Px + I + 3.0, Py + I + 3.0, W, W);
         Fill (Cr);
         Set_Player_Color (Cr, UR.Owner);
         Rectangle (Cr, Px + I + 3.0, Py + I + 3.0, W, W);
         Set_Line_Width (Cr, 1.0);
         Stroke (Cr);
      end if;
      Set_Player_Color (Cr, UR.Owner);
      Rectangle (Cr, Px + I, Py + I, W, W);
      Fill_Preserve (Cr);
      if Highlight then
         Set_RGB (Cr, 1.0, 1.0, 0.2);
         Set_Line_Width (Cr, 3.0);
      elsif UR.Order = Fortified then
         Set_RGB (Cr, 0.35, 0.35, 0.35);
         Set_Line_Width (Cr, 3.5);
      elsif Unit_Table (UR.Kind).Ship then
         Set_RGB (Cr, 0.0, 0.1, 0.5);
         Set_Line_Width (Cr, 2.5);
      elsif Unit_Table (UR.Kind).Air then
         Set_RGB (Cr, 0.35, 0.65, 1.0);
         Set_Line_Width (Cr, 2.5);
      else
         Set_RGB (Cr, 0.0, 0.0, 0.0);
         Set_Line_Width (Cr, 1.5);
      end if;
      Stroke (Cr);

      Select_Font_Face (Cr, "Sans", Cairo_Font_Slant_Normal,
                        Cairo_Font_Weight_Bold);
      Set_Font_Size (Cr, Ts * 0.36);
      if Is_Light (UR.Owner) then
         Set_RGB (Cr, 0.0, 0.0, 0.0);
      else
         Set_RGB (Cr, 1.0, 1.0, 1.0);
      end if;
      if Ts >= 28.0 then
         Draw_Icon (Cr, Px + I + W * 0.1, Py + I + W * 0.08, W * 0.8,
                    UR.Kind);
      else
         Text_Centered (Cr, Px + Ts / 2.0, Py + Ts / 2.0,
                        Unit_Table (UR.Kind).Abbrev);
      end if;

      if UR.Veteran then
         Set_RGB (Cr, 1.0, 0.8, 0.0);
         Tri (Cr, Px + I + 1.0, Py + I + 1.0, Px + I + Ts * 0.2, Py + I + 1.0,
              Px + I + 1.0, Py + I + Ts * 0.2);
         Fill (Cr);
      end if;

      if UR.HP < Max then
         declare
            F : constant Float := Float (UR.HP) / Float (Max);
         begin
            Set_RGB (Cr, 0.1, 0.1, 0.1);
            Rectangle (Cr, Px + I, Py + Ts - I - 1.0, W, 4.0);
            Fill (Cr);
            if F > 0.66 then
               Set_RGB (Cr, 0.1, 0.9, 0.1);
            elsif F > 0.33 then
               Set_RGB (Cr, 1.0, 0.85, 0.0);
            else
               Set_RGB (Cr, 1.0, 0.1, 0.1);
            end if;
            Rectangle (Cr, Px + I, Py + Ts - I - 1.0, W * Gdouble (F), 4.0);
            Fill (Cr);
         end;
      end if;

      case UR.Order is
         when Fortified        => Letter := 'F';
         when Sentry           => Letter := 'S';
         when Build_Road       => Letter := 'R';
         when Build_Railroad   => Letter := 'T';
         when Build_Irrigation => Letter := 'I';
         when Build_Mine       => Letter := 'M';
         when Clean_Up         => Letter := 'P';
         when Go_To            => Letter := 'G';
         when Explore          => Letter := 'X';
         when Auto_Work        => Letter := 'A';
         when No_Order         => Letter := ' ';
      end case;
      if Letter /= ' ' then
         Set_Font_Size (Cr, Ts * 0.26);
         Text_Outlined (Cr, Px + Ts - I - Ts * 0.04, Py + I + Ts * 0.06,
                        (1 => Letter));
      end if;
   end Draw_Unit;

   procedure Draw_Fog (Cr : Cairo_Context; Px, Py, Ts : Gdouble) is
   begin
      Set_Source_Rgba (Cr, 0.0, 0.0, 0.0, 0.42);
      Rectangle (Cr, Px, Py, Ts + 0.5, Ts + 0.5);
      Fill (Cr);
   end Draw_Fog;

end Render;
