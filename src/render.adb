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

      --  road
      if T.Road and then T.City = No_City then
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
      Text_Centered (Cr, Px + Ts / 2.0, Py + Ts / 2.0,
                     Unit_Table (UR.Kind).Abbrev);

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
         when Build_Irrigation => Letter := 'I';
         when Build_Mine       => Letter := 'M';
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
