-- ***************************************************************************
--                              Ada Empires - UI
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

with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Containers.Indefinite_Vectors;
with Ada.Environment_Variables;
with Glib; use Glib;
with Glib.Main;
with Cairo; use Cairo;
with Gdk.Event; use Gdk.Event;
with Gdk.Types; use Gdk.Types;
with Gdk.Types.Keysyms; use Gdk.Types.Keysyms;
with Gtk.Main;
with Gtk.Window; use Gtk.Window;
with Gtk.Widget; use Gtk.Widget;
with Gtk.Box; use Gtk.Box;
with Gtk.Button; use Gtk.Button;
with Gtk.Drawing_Area; use Gtk.Drawing_Area;
with Gtk.Enums; use Gtk.Enums;
with Gtk.Frame; use Gtk.Frame;
with Gtk.Label; use Gtk.Label;
with Gtk.Menu; use Gtk.Menu;
with Gtk.Menu_Bar; use Gtk.Menu_Bar;
with Gtk.Menu_Item; use Gtk.Menu_Item;
with Gtk.Scrolled_Window; use Gtk.Scrolled_Window;
with Civ_Types; use Civ_Types;
with Rules; use Rules;
with World; use World;
with Logic; use Logic;
with Setup;
with Paths;
with Sound;
with Gtk.Check_Menu_Item; use Gtk.Check_Menu_Item;
with Game_Flow;
with AI;
with Render;
with UI_Dialogs;

package body UI is

   NL : constant String := (1 => ASCII.LF);

   Win         : Gtk_Window;
   Map_Area    : Gtk_Drawing_Area;
   Mini_Area   : Gtk_Drawing_Area;
   Status_Lbl  : Gtk_Label;
   Unit_Lbl    : Gtk_Label;
   Tile_Lbl    : Gtk_Label;
   Msg_Lbl     : Gtk_Label;
   End_Btn     : Gtk_Button;

   Tile_Size   : Integer := 40;
   Center_X    : Integer := 0;
   Center_Y    : Integer := 0;
   Selected    : Unit_Id := No_Unit;
   Blink_Off   : Boolean := False;
   Goto_Mode   : Boolean := False;
   Hover_X     : Integer := -1;
   Hover_Y     : Integer := -1;
   Hint        : Unbounded_String;
   Game_Ready  : Boolean := False;
   Mini_Scale  : constant := 3;     --  pixels per tile on the largest map
   Show_Grid   : Boolean := False;
   Grid_Item   : Gtk_Check_Menu_Item;
   Auto_End    : Boolean := False;

   --  Mini-map scale that fills the frame for the current map size.
   function Mini_S return Gdouble is
     (Gdouble'Min (Gdouble (Max_W * Mini_Scale) / Gdouble (Map_W),
                   Gdouble (Max_H * Mini_Scale) / Gdouble (Map_H)));
   Path_X, Path_Y : Paths.Coord_Array;
   Path_N      : Natural := 0;
   Path_Turns  : Natural := 0;

   package String_Vectors is new Ada.Containers.Indefinite_Vectors
     (Positive, String);
   Pending : String_Vectors.Vector;

   procedure Start_Human_Turn;
   procedure End_Turn;
   procedure Do_Save (Path : String);
   procedure Do_Load (Path : String);

   ------------------------------------------------------------------
   --  Callbacks for the rules engine
   ------------------------------------------------------------------
   procedure Notify_CB (Text : String) is
   begin
      Pending.Append (Text);
   end Notify_CB;

   function Ask_CB (Text : String) return Boolean is
   begin
      return UI_Dialogs.Ask (Text);
   end Ask_CB;

   procedure Show_Pending is
   begin
      while not Pending.Is_Empty loop
         declare
            S : constant String := Pending.First_Element;
         begin
            Pending.Delete_First;
            UI_Dialogs.Info (S);
         end;
      end loop;
   end Show_Pending;

   ------------------------------------------------------------------
   --  View helpers
   ------------------------------------------------------------------
   function View_W return Gdouble is
   begin
      return Gdouble (Map_Area.Get_Allocated_Width);
   end View_W;

   function View_H return Gdouble is
   begin
      return Gdouble (Map_Area.Get_Allocated_Height);
   end View_H;

   procedure Screen_To_Tile (Px, Py : Gdouble; X, Y : out Integer) is
      Ts : constant Gdouble := Gdouble (Tile_Size);
      OX : constant Gdouble := View_W / 2.0 - Ts / 2.0;
      OY : constant Gdouble := View_H / 2.0 - Ts / 2.0;
   begin
      X := Wrap_X (Center_X + Integer (Gdouble'Floor ((Px - OX) / Ts)));
      Y := Center_Y + Integer (Gdouble'Floor ((Py - OY) / Ts));
   end Screen_To_Tile;

   procedure Center_On (X, Y : Integer) is
   begin
      Center_X := Wrap_X (X);
      Center_Y := Integer'Max (0, Integer'Min (Map_H - 1, Y));
   end Center_On;

   procedure Ensure_Visible (X, Y : Integer) is
      Cols : constant Integer := Integer (View_W) / Tile_Size;
      Rows : constant Integer := Integer (View_H) / Tile_Size;
      DX   : constant Integer := Delta_X (Center_X, X);
      DY   : constant Integer := Y - Center_Y;
   begin
      if abs DX > Cols / 2 - 2 or else abs DY > Rows / 2 - 2 then
         Center_On (X, Y);
      end if;
   end Ensure_Visible;

   function Top_Unit (X, Y : Integer) return Unit_Id is
      Cur : Unit_Id := G.Map (X, Y).Units;
   begin
      if Selected /= No_Unit and then G.Units (Selected).Alive
        and then G.Units (Selected).X = X and then G.Units (Selected).Y = Y
      then
         return Selected;
      end if;
      if G.Map (X, Y).Terrain = Ocean then
         while Cur /= No_Unit loop
            if Is_Ship (Cur) then
               return Cur;
            end if;
            Cur := G.Units (Cur).Next;
         end loop;
      end if;
      return Best_Defender (X, Y, No_Unit);
   end Top_Unit;

   ------------------------------------------------------------------
   --  Panel
   ------------------------------------------------------------------
   function Percent (N : Natural) return String is
   begin
      return Img (N * 10) & "%";
   end Percent;

   procedure Update_Panel is
      PR : Player_Rec renames G.Players (Human);
      Res : Unbounded_String;
      Msgs : Unbounded_String;
   begin
      if not Game_Ready then
         return;
      end if;
      if PR.Researching /= No_Tech then
         Res := To_Unbounded_String
           (Img (Tech_Table (PR.Researching).Name) & " "
            & Img (PR.Bulbs) & "/" & Img (Tech_Cost (Human)));
      elsif Any_Research (Human) then
         Res := To_Unbounded_String ("(nothing - choose!)");
      else
         Res := To_Unbounded_String ("Future Tech " & Img (PR.Bulbs) & "/"
                                     & Img (Tech_Cost (Human)));
      end if;
      Status_Lbl.Set_Markup
        ("<b>" & Civ_Name (Human) & "</b>   " & Year_String (G.Turn)
         & "  (turn " & Img (G.Turn) & ")" & NL
         & "Government: " & Img (Gov_Table (PR.Gov).Name)
         & (if PR.Anarchy_Turns > 0 then " (" & Img (PR.Anarchy_Turns)
            & " more)" else "") & NL
         & "Gold: <b>" & Img (PR.Gold) & "</b> ("
         & (if Gold_Income (Human) >= 0 then "+" else "")
         & Img (Gold_Income (Human)) & ")   "
         & "Tax " & Percent (PR.Tax) & " Lux " & Percent (PR.Lux)
         & " Sci " & Percent (10 - PR.Tax - PR.Lux) & NL
         & "Science: " & To_String (Res) & " (+"
         & Img (Research_Income (Human)) & ")" & NL
         & "Cities: " & Img (City_Count (Human)) & "   Score: "
         & Img (Score (Human))
         & (if Polluted_Tiles > 0 or else G.Warming > 0 then
              NL & "Pollution: " & Img (Polluted_Tiles) & " tiles  "
              & (if G.Warming >= 60 then "<span foreground='#d02020'><b>"
                 else "<b>")
              & "Warming " & Img (G.Warming) & "%"
              & (if G.Warming >= 60 then "</b></span>" else "</b>")
              & (if Warming_Trend > 0 then " (rising)"
                 elsif Warming_Trend < 0 then " (falling)" else "")
            else ""));

      if Selected /= No_Unit and then G.Units (Selected).Alive then
         declare
            UR : Unit_Rec renames G.Units (Selected);
            UI_T : Unit_Info renames Unit_Table (UR.Kind);
            Ord : constant String :=
              (case UR.Order is
                  when No_Order => "none",
                  when Fortified => "fortified",
                  when Sentry => "sentry",
                  when Build_Road => "building road ("
                                     & Img (UR.Work_Left) & ")",
                  when Build_Railroad => "building railroad ("
                                         & Img (UR.Work_Left) & ")",
                  when Build_Irrigation => "irrigating ("
                                           & Img (UR.Work_Left) & ")",
                  when Build_Mine => "mining (" & Img (UR.Work_Left) & ")",
                  when Clean_Up => "cleaning up (" & Img (UR.Work_Left)
                                   & ")",
                  when Go_To => "going to " & Img (UR.Goto_X) & ","
                                & Img (UR.Goto_Y),
                  when Explore => "exploring",
                  when Auto_Work => "automated");
            Moves_Whole : constant Integer := UR.Moves / 3;
            Moves_Frac  : constant Integer := UR.Moves mod 3;
         begin
            Unit_Lbl.Set_Markup
              ("<b>" & Unit_Name (Selected) & "</b>"
               & (if UR.Veteran then " (veteran)" else "") & NL
               & "Att " & Img (UI_T.Attack) & "  Def " & Img (UI_T.Defense)
               & "  Moves " & Img (Moves_Whole)
               & (if Moves_Frac > 0 then " " & Img (Moves_Frac) & "/3" else "")
               & "/" & Img (UI_T.Moves)
               & "  HP " & Img (UR.HP) & "/" & Img (Max_HP (UR.Kind)) & NL
               & "Home: " & City_Name (UR.Home) & "   Orders: " & Ord
               & (if UI_T.Air then
                    NL & (if At_Base (Selected) then "Fuel: full (at base)"
                          else "<b>Fuel: must land in a city or carrier "
                          & (if UI_T.Fuel - UR.Fuel_Used <= 1
                             then "this turn" else "by next turn")
                          & "</b>")
                  else "")
               & (if Upgrade_Target (Human, UR.Kind) /= UR.Kind then
                    NL & "Can upgrade to "
                    & Img (Unit_Table (Upgrade_Target (Human, UR.Kind)).Name)
                    & " for" & Natural'Image (Upgrade_Cost (Selected))
                    & " gold in a city (Shift+U)"
                  else "")
               & (if Units_On (UR.X, UR.Y) > 1 then
                    NL & "Stack: " & Img (Units_On (UR.X, UR.Y)) & " units"
                  else "")
               & (if Length (Hint) > 0 then
                    NL & "<i>" & To_String (Hint) & "</i>" else ""));
         end;
      else
         Unit_Lbl.Set_Markup
           ("<b>No unit selected.</b>" & NL
            & "Press <b>Enter</b> to end the turn."
            & (if Length (Hint) > 0 then
                 NL & "<i>" & To_String (Hint) & "</i>" else ""));
      end if;

      for I in 1 .. Natural'Min (14, Message_Count) loop
         Append (Msgs, Get_Message (I) & NL);
      end loop;
      Msg_Lbl.Set_Text (To_String (Msgs));
   end Update_Panel;

   procedure Update_Tile_Info is
      X : constant Integer := Hover_X;
      Y : constant Integer := Hover_Y;
      S : Unbounded_String;
   begin
      if X < 0 or else not On_Map (Y) or else not Explored (Human, X, Y) then
         Tile_Lbl.Set_Text ("");
         return;
      end if;
      declare
         T  : Tile_Rec renames G.Map (X, Y);
         Yl : constant Yield := Tile_Yield (X, Y, Human, No_City);
      begin
         Append (S, Img (Terrain_Table (T.Terrain).Name));
         if T.Special then
            Append (S, " (" & Img (Terrain_Table (T.Terrain).Special_Name)
                    & ")");
         end if;
         if T.River then
            Append (S, ", river");
         end if;
         if T.Road then
            Append (S, ", road");
         end if;
         if T.Irrigation then
            Append (S, ", irrigated");
         end if;
         if T.Mine then
            Append (S, ", mine");
         end if;
         if T.Hut then
            Append (S, ", village");
         end if;
         Append (S, NL & "Food " & Img (Yl.Food) & "  Shields "
                 & Img (Yl.Shields) & "  Trade " & Img (Yl.Trade)
                 & "   Defence +"
                 & Img (Terrain_Table (T.Terrain).Defense - 100) & "%");
         if T.City /= No_City then
            Append (S, NL & "City: " & City_Name (T.City) & " ("
                    & Civ_Name (G.Cities (T.City).Owner) & ", size "
                    & Img (G.Cities (T.City).Size) & ")");
         end if;
         if Visible (Human, X, Y) and then T.Units /= No_Unit then
            declare
               U : constant Unit_Id := Top_Unit (X, Y);
            begin
               Append (S, NL & Civ_Adj (G.Units (U).Owner) & " "
                       & Unit_Name (U)
                       & (if Units_On (X, Y) > 1 then
                            " (+" & Img (Units_On (X, Y) - 1) & ")" else ""));
               if G.Units (U).Owner /= Human and then Selected /= No_Unit
                 and then G.Units (Selected).Alive
                 and then Unit_Table (G.Units (Selected).Kind).Attack > 0
               then
                  declare
                     D : constant Unit_Id := Best_Defender (X, Y, Selected);
                  begin
                     Append (S, NL & "Attack odds for your "
                             & Unit_Name (Selected) & ": "
                             & Img (Integer (Win_Chance (Selected, D) * 100.0))
                             & "% (vs " & Unit_Name (D) & ")");
                  end;
               end if;
            end;
         end if;
      end;
      Tile_Lbl.Set_Text (To_String (S));
   end Update_Tile_Info;

   --  Route preview: in go-to mode towards the hovered tile, otherwise
   --  towards the selected unit's go-to destination.
   procedure Update_Path is
      U  : constant Unit_Id := Selected;
      TX, TY : Integer;
   begin
      Path_N := 0;
      if U = No_Unit or else not G.Units (U).Alive then
         return;
      end if;
      if Goto_Mode and then Hover_X >= 0 and then On_Map (Hover_Y) then
         TX := Hover_X;
         TY := Hover_Y;
      elsif G.Units (U).Order = Go_To then
         TX := G.Units (U).Goto_X;
         TY := G.Units (U).Goto_Y;
      else
         return;
      end if;
      if not Explored (Human, TX, TY) then
         return;
      end if;
      Paths.Flood (U, 3000, TX, TY, Known_Only => True);
      if Paths.Cost (TX, TY) >= Paths.Unreachable then
         return;
      end if;
      Paths.Trace (TX, TY, Path_X, Path_Y, Path_N);
      declare
         Cost : constant Integer := Paths.Cost (TX, TY);
         Full : constant Integer := Full_Moves (U);
         Now  : constant Integer := G.Units (U).Moves;
      begin
         if Cost <= Now then
            Path_Turns := 1;
         else
            Path_Turns := 1 + (Cost - Now + Full - 1) / Full;
         end if;
      end;
   end Update_Path;

   procedure Refresh is
   begin
      if not Game_Ready then
         return;
      end if;
      Update_Path;
      Update_Panel;
      Update_Tile_Info;
      Map_Area.Queue_Draw;
      Mini_Area.Queue_Draw;
   end Refresh;

   ------------------------------------------------------------------
   --  Drawing
   ------------------------------------------------------------------
   function Map_Draw
     (Self : access Gtk_Widget_Record'Class; Cr : Cairo_Context)
      return Boolean
   is
      pragma Unreferenced (Self);
      Ts : constant Gdouble := Gdouble (Tile_Size);
      W  : constant Gdouble := View_W;
      H  : constant Gdouble := View_H;
      HC : constant Integer := Integer (W / Ts / 2.0) + 2;
      HR : constant Integer := Integer (H / Ts / 2.0) + 2;
      OX : constant Gdouble := W / 2.0 - Ts / 2.0;
      OY : constant Gdouble := H / 2.0 - Ts / 2.0;

      function PX (SX : Integer) return Gdouble is
        (OX + Gdouble (SX) * Ts);
      function PY (SY : Integer) return Gdouble is
        (OY + Gdouble (SY) * Ts);
   begin
      Render.Set_RGB (Cr, 0.0, 0.0, 0.0);
      Paint (Cr);
      if not Game_Ready then
         return True;
      end if;

      --  pass 1: terrain, cities, units
      for SY in -HR .. HR loop
         for SX in -HC .. HC loop
            declare
               X : constant Integer := Wrap_X (Center_X + SX);
               Y : constant Integer := Center_Y + SY;
            begin
               if On_Map (Y) and then Explored (Human, X, Y) then
                  Render.Draw_Terrain (Cr, PX (SX), PY (SY), Ts, X, Y);
                  declare
                     C   : constant City_Id := G.Map (X, Y).City;
                     Vis : constant Boolean := Visible (Human, X, Y);
                     U   : Unit_Id;
                  begin
                     if C /= No_City then
                        Render.Draw_City
                          (Cr, PX (SX), PY (SY), Ts, C,
                           Vis and then G.Map (X, Y).Units /= No_Unit);
                     end if;
                     if Vis and then G.Map (X, Y).Units /= No_Unit then
                        U := Top_Unit (X, Y);
                        if U = Selected and then Blink_Off then
                           null;
                        elsif C = No_City or else U = Selected then
                           Render.Draw_Unit
                             (Cr, PX (SX), PY (SY), Ts, U,
                              Units_On (X, Y) > 1, U = Selected);
                        end if;
                     end if;
                     if not Vis then
                        Render.Draw_Fog (Cr, PX (SX), PY (SY), Ts);
                     end if;
                  end;
               end if;
            end;
         end loop;
      end loop;

      --  pass 2: city names on top
      for SY in -HR .. HR loop
         for SX in -HC .. HC loop
            declare
               X : constant Integer := Wrap_X (Center_X + SX);
               Y : constant Integer := Center_Y + SY;
            begin
               if On_Map (Y) and then Explored (Human, X, Y)
                 and then G.Map (X, Y).City /= No_City
               then
                  Render.Draw_City_Name (Cr, PX (SX), PY (SY), Ts,
                                         G.Map (X, Y).City);
               end if;
            end;
         end loop;
      end loop;

      --  grid
      if Show_Grid then
         Set_Source_Rgba (Cr, 0.0, 0.0, 0.0, 0.25);
         Set_Line_Width (Cr, 1.0);
         for SX in -HC .. HC loop
            Move_To (Cr, PX (SX), 0.0);
            Line_To (Cr, PX (SX), H);
         end loop;
         for SY in -HR .. HR loop
            Move_To (Cr, 0.0, PY (SY));
            Line_To (Cr, W, PY (SY));
         end loop;
         Stroke (Cr);
      end if;

      --  planned route
      if Path_N > 1 then
         for I in 2 .. Path_N loop
            declare
               SX : constant Integer := Delta_X (Center_X, Path_X (I));
               SY : constant Integer := Path_Y (I) - Center_Y;
               Last : constant Boolean := I = Path_N;
            begin
               if Last then
                  Render.Set_RGB (Cr, 1.0, 0.9, 0.1);
                  Arc (Cr, PX (SX) + Ts / 2.0, PY (SY) + Ts / 2.0, Ts * 0.22,
                       0.0, 6.2832);
                  Cairo.Fill (Cr);
                  Select_Font_Face (Cr, "Sans", Cairo_Font_Slant_Normal,
                                    Cairo_Font_Weight_Bold);
                  Set_Font_Size (Cr, Ts * 0.3);
                  Render.Set_RGB (Cr, 0.0, 0.0, 0.0);
                  Render.Text_Centered (Cr, PX (SX) + Ts / 2.0,
                                        PY (SY) + Ts / 2.0, Img (Path_Turns));
               else
                  Render.Set_RGB (Cr, 1.0, 0.9, 0.1);
                  Arc (Cr, PX (SX) + Ts / 2.0, PY (SY) + Ts / 2.0, Ts * 0.08,
                       0.0, 6.2832);
                  Cairo.Fill (Cr);
               end if;
            end;
         end loop;
      end if;

      --  hover / goto cursor
      if Hover_X >= 0 and then On_Map (Hover_Y) then
         declare
            SX : constant Integer := Delta_X (Center_X, Hover_X);
            SY : constant Integer := Hover_Y - Center_Y;
         begin
            if Goto_Mode then
               Render.Set_RGB (Cr, 1.0, 1.0, 0.0);
               Set_Line_Width (Cr, 2.5);
            else
               Set_Source_Rgba (Cr, 1.0, 1.0, 1.0, 0.5);
               Set_Line_Width (Cr, 1.0);
            end if;
            Rectangle (Cr, PX (SX) + 1.0, PY (SY) + 1.0, Ts - 2.0, Ts - 2.0);
            Stroke (Cr);
         end;
      end if;
      return True;
   exception
      when E : others =>
         UI_Dialogs.Report_Error (E, Popup => False);
         return True;
   end Map_Draw;

   function Mini_Draw
     (Self : access Gtk_Widget_Record'Class; Cr : Cairo_Context)
      return Boolean
   is
      pragma Unreferenced (Self);
      S : constant Gdouble := Mini_S;
      R, Gr, B : Float;
      Ok : Boolean;
      pragma Unreferenced (Ok);
   begin
      Render.Set_RGB (Cr, 0.0, 0.0, 0.0);
      Paint (Cr);
      if not Game_Ready then
         return True;
      end if;
      for X in 0 .. Map_W - 1 loop
         for Y in 0 .. Map_H - 1 loop
            if Explored (Human, X, Y) then
               declare
                  T : Tile_Rec renames G.Map (X, Y);
               begin
                  if T.City /= No_City then
                     Render.Set_Player_Color (Cr, G.Cities (T.City).Owner);
                  elsif T.Units /= No_Unit and then Visible (Human, X, Y) then
                     Render.Set_Player_Color (Cr, G.Units (T.Units).Owner);
                  else
                     Ok := Render.Terrain_Color (T.Terrain, R, Gr, B);
                     if not Visible (Human, X, Y) then
                        R := R * 0.7;
                        Gr := Gr * 0.7;
                        B := B * 0.7;
                     end if;
                     Render.Set_RGB (Cr, R, Gr, B);
                  end if;
                  Rectangle (Cr, Gdouble (X) * S, Gdouble (Y) * S, S, S);
                  Cairo.Fill (Cr);
               end;
            end if;
         end loop;
      end loop;
      --  viewport
      declare
         Cols : constant Gdouble := View_W / Gdouble (Tile_Size);
         Rows : constant Gdouble := View_H / Gdouble (Tile_Size);
         X0   : constant Gdouble := (Gdouble (Center_X) - Cols / 2.0) * S;
         Y0   : constant Gdouble := (Gdouble (Center_Y) - Rows / 2.0) * S;
      begin
         Render.Set_RGB (Cr, 1.0, 1.0, 1.0);
         Set_Line_Width (Cr, 1.0);
         Rectangle (Cr, X0, Y0, Cols * S, Rows * S);
         Stroke (Cr);
         if X0 < 0.0 then
            Rectangle (Cr, X0 + Gdouble (Map_W) * S, Y0, Cols * S, Rows * S);
            Stroke (Cr);
         elsif X0 + Cols * S > Gdouble (Map_W) * S then
            Rectangle (Cr, X0 - Gdouble (Map_W) * S, Y0, Cols * S, Rows * S);
            Stroke (Cr);
         end if;
      end;
      return True;
   exception
      when E : others =>
         UI_Dialogs.Report_Error (E, Popup => False);
         return True;
   end Mini_Draw;

   ------------------------------------------------------------------
   --  Selection and turn flow
   ------------------------------------------------------------------
   procedure Select_Unit (U : Unit_Id) is
   begin
      Selected := U;
      Hint := Null_Unbounded_String;
      if U /= No_Unit then
         Ensure_Visible (G.Units (U).X, G.Units (U).Y);
      end if;
   end Select_Unit;

   procedure Select_Next is
      Start : constant Integer := (if Selected = No_Unit then 0 else Selected);
      U     : Integer;
   begin
      for I in 1 .. Max_Units loop
         U := (Start + I - 1) mod Max_Units + 1;
         if G.Units (U).Alive and then G.Units (U).Owner = Human
           and then Needs_Orders (U) and then U /= Selected
         then
            Select_Unit (U);
            return;
         end if;
      end loop;
      if Selected /= No_Unit and then Needs_Orders (Selected) then
         return;
      end if;
      Selected := No_Unit;
   end Select_Next;

   procedure After_Action is
   begin
      Show_Pending;
      if Selected /= No_Unit
        and then (not G.Units (Selected).Alive
                  or else G.Units (Selected).Owner /= Human
                  or else not Needs_Orders (Selected))
      then
         declare
            H : constant Unbounded_String := Hint;
         begin
            Select_Next;
            if Selected = No_Unit then
               Hint := H;
            end if;
         end;
      elsif Selected = No_Unit then
         Select_Next;
      end if;
      if not G.Players (Human).Alive then
         G.Game_Over := True;
      end if;
      Refresh;
      if Auto_End and then Selected = No_Unit and then not G.Game_Over
        and then Pending.Is_Empty
      then
         End_Turn;
      end if;
   end After_Action;

   procedure New_Game_Flow;

   procedure Game_Over_Screen is
      Msg : Unbounded_String;
   begin
      case Game_Flow.Status is
         when Game_Flow.Victory =>
            Msg := To_Unbounded_String
              ("VICTORY! You have conquered the world.");
         when Game_Flow.Defeat =>
            Msg := To_Unbounded_String
              ("Your civilization has fallen. Game over.");
         when Game_Flow.Space_Victory =>
            Msg := To_Unbounded_String
              ("VICTORY! Your colonists set out for the stars. Your "
               & "civilization will be remembered forever.");
         when Game_Flow.Space_Defeat =>
            Msg := To_Unbounded_String
              ("The " & Civ_Name (G.Space_Winner) & " have reached the stars "
               & "first. Their civilization will dominate history.");
         when others =>
            Msg := To_Unbounded_String
              ("The game has reached its final year.");
      end case;
      Append (Msg, NL & NL & "Final scores:" & NL);
      for P in 1 .. G.Num_Players loop
         if G.Players (P).Alive then
            Append (Msg, "  " & Civ_Name (P) & ": " & Img (Score (P)) & NL);
         end if;
      end loop;
      UI_Dialogs.Info (To_String (Msg));
      if UI_Dialogs.Ask ("Start a new game?") then
         New_Game_Flow;
      else
         Gtk.Main.Main_Quit;
      end if;
   end Game_Over_Screen;

   procedure Start_Human_Turn is
   begin
      Show_Pending;
      if G.Game_Over then
         Refresh;
         Game_Over_Screen;
         return;
      end if;
      if G.Players (Human).Researching = No_Tech and then Any_Research (Human)
      then
         Refresh;
         UI_Dialogs.Research_Dialog;
      end if;
      for C in City_Index loop
         if G.Cities (C).Alive and then G.Cities (C).Owner = Human
           and then G.Cities (C).Needs_Choice
         then
            Refresh;
            Center_On (G.Cities (C).X, G.Cities (C).Y);
            UI_Dialogs.City_Dialog (C);
         end if;
      end loop;
      Selected := No_Unit;
      Hint := Null_Unbounded_String;
      Select_Next;
      if Selected = No_Unit then
         Hint := To_Unbounded_String ("All units have orders.");
      end if;
      Refresh;
   end Start_Human_Turn;

   procedure End_Turn is
   begin
      if not Game_Ready or else G.Game_Over then
         return;
      end if;
      Goto_Mode := False;
      Hint := To_Unbounded_String ("The other civilizations are moving...");
      Game_Flow.End_Human_Turn;
      Start_Human_Turn;
   exception
      when E : others =>
         UI_Dialogs.Report_Error (E, Popup => True);
         Hint := Null_Unbounded_String;
         Start_Human_Turn;
   end End_Turn;

   procedure New_Game_Flow is
      Opt : Setup.Game_Options;
   begin
      if not UI_Dialogs.New_Game_Dialog (Opt) then
         if not Game_Ready then
            Gtk.Main.Main_Quit;
         end if;
         return;
      end if;
      Setup.New_Game (Opt);
      UI_Dialogs.Reset_Game_Session;
      Path_N := 0;
      Game_Ready := True;
      Selected := No_Unit;
      for U in Unit_Index loop
         if G.Units (U).Alive and then G.Units (U).Owner = Human then
            Center_On (G.Units (U).X, G.Units (U).Y);
            exit;
         end if;
      end loop;
      Start_Human_Turn;
   end New_Game_Flow;

   ------------------------------------------------------------------
   --  Unit commands
   ------------------------------------------------------------------
   procedure Do_Move (DX, DY : Integer) is
      U : constant Unit_Id := Selected;
      R : Move_Result;
      NX, NY : Integer;
   begin
      if U = No_Unit or else not G.Units (U).Alive then
         return;
      end if;
      NX := G.Units (U).X + DX;
      NY := G.Units (U).Y + DY;
      if G.Units (U).Order = Go_To or else G.Units (U).Order = Explore
        or else G.Units (U).Order = Auto_Work
      then
         G.Units (U).Order := No_Order;
      end if;
      if G.Units (U).Kind = Nuclear and then On_Map (NY)
        and then Tile_Owner (NX, NY) /= No_Player
        and then Tile_Owner (NX, NY) /= Human
      then
         declare
            Shield : constant City_Id := SDI_Protects (Human, NX, NY);
         begin
            if not UI_Dialogs.Ask
              ("Launch a nuclear strike on the "
               & Civ_Adj (Tile_Owner (NX, NY))
               & (if City_At (NX, NY) /= No_City then " city of "
                  & City_Name (City_At (NX, NY)) else " units")
               & "? Everything within one tile will be destroyed, cities"
               & " lose half their people, and every civilization will"
               & " hate you."
               & (if Shield /= No_City then " Warning: the SDI Defense of "
                  & City_Name (Shield) & " will shoot the missile down!"
                  else ""))
            then
               Hint := To_Unbounded_String ("Launch cancelled.");
               Refresh;
               return;
            end if;
         end;
      --  warn before a likely losing attack
      elsif On_Map (NY) and then G.Map (Wrap_X (NX), NY).Units /= No_Unit
        and then At_War (Human, Tile_Owner (NX, NY))
        and then Can_Attack_Tile (U, NX, NY)
      then
         declare
            Odds : constant Float :=
              Win_Chance (U, Best_Defender (NX, NY, U));
         begin
            if Odds < 0.5
              and then not UI_Dialogs.Ask
                ("Your " & Unit_Name (U) & " has only a"
                 & Integer'Image (Integer (Odds * 100.0))
                 & "% chance of winning against the "
                 & Civ_Adj (Tile_Owner (NX, NY)) & " "
                 & Unit_Name (Best_Defender (NX, NY, U))
                 & ". Attack anyway?")
            then
               Hint := To_Unbounded_String ("Attack cancelled.");
               Refresh;
               return;
            end if;
         end;
      end if;
      R := Move (U, NX, NY);
      if R = Need_War then
         declare
            Q : constant Player_Id := Tile_Owner (NX, NY);
         begin
            if UI_Dialogs.Ask
              (case G.Players (Human).Relations (Q) is
                  when Ceasefire | Peace =>
                     "You have a "
                     & (if G.Players (Human).Relations (Q) = Ceasefire
                        then "ceasefire" else "peace treaty")
                     & " with the " & Civ_Name (Q)
                     & ". Break it and declare war? Every civilization will"
                     & " trust you less.",
                  when others =>
                     "Declare war on the " & Civ_Name (Q) & "?")
            then
               Declare_War (Human, Q);
               R := Move (U, NX, NY);
            else
               Hint := To_Unbounded_String ("Cancelled.");
            end if;
         end;
      end if;
      case R is
         when Zoc_Blocked =>
            Hint := To_Unbounded_String
              ("Zone of control: cannot move between enemy units.");
         when Bad_Terrain =>
            Hint := To_Unbounded_String ("The unit cannot go there.");
         when Blocked =>
            if On_Map (NY) and then Aloft (NX, NY)
              and then G.Units (U).Kind /= Fighter
            then
               Hint := To_Unbounded_String
                 ("Only fighters can attack aircraft in flight.");
            elsif Is_Air (U) and then City_At (NX, NY) /= No_City then
               Hint := To_Unbounded_String
                 ("Aircraft cannot capture cities.");
            else
               Hint := To_Unbounded_String ("Blocked.");
            end if;
         when Nuked =>
            Hint := To_Unbounded_String ("The missile has struck.");
         when No_Moves =>
            Hint := To_Unbounded_String ("Out of moves.");
         when Attacked_Won =>
            Hint := To_Unbounded_String ("Victory!");
         when Attacked_Lost =>
            Hint := To_Unbounded_String ("Your unit was destroyed.");
         when Trade_Done =>
            Hint := To_Unbounded_String ("The caravan has done its job.");
         when Spy_Done =>
            Hint := To_Unbounded_String ("Mission complete.");
         when others =>
            Hint := Null_Unbounded_String;
      end case;
      if G.Units (U).Alive and then G.Units (U).Owner = Human then
         Ensure_Visible (G.Units (U).X, G.Units (U).Y);
      end if;
      After_Action;
   end Do_Move;

   procedure Do_Work (O : Work_Order) is
      U : constant Unit_Id := Selected;
   begin
      if U = No_Unit then
         return;
      end if;
      if G.Units (U).Kind /= Settlers then
         Hint := To_Unbounded_String ("Only Settlers can do that.");
      elsif Can_Work (U, O) then
         Start_Work (U, O);
      else
         Hint := To_Unbounded_String ("Cannot do that here.");
      end if;
      After_Action;
   end Do_Work;

   procedure Set_Goto (U : Unit_Id; X, Y : Integer) is
   begin
      if U = No_Unit or else not G.Units (U).Alive
        or else G.Units (U).Owner /= Human
      then
         return;
      end if;
      if not Explored (Human, X, Y) then
         Hint := To_Unbounded_String ("Unknown destination.");
         return;
      end if;
      G.Units (U).Order := Go_To;
      G.Units (U).Goto_X := X;
      G.Units (U).Goto_Y := Y;
      G.Units (U).Done := False;
      if G.Units (U).Moves > 0 then
         Do_Goto (U);
      end if;
      if G.Units (U).Alive and then G.Units (U).Order = Go_To
        and then G.Units (U).Moves = 0
      then
         Hint := Null_Unbounded_String;
      end if;
   end Set_Goto;

   procedure Unit_Command (Ch : Character) is
      U : constant Unit_Id := Selected;
   begin
      Hint := Null_Unbounded_String;
      case Ch is
         when 'n' | 'w' =>
            Select_Next;
            Refresh;
            return;
         when 'c' =>
            if U /= No_Unit then
               Center_On (G.Units (U).X, G.Units (U).Y);
            end if;
            Refresh;
            return;
         when 't' =>
            UI_Dialogs.Tax_Dialog;
            return;
         when 'h' =>
            UI_Dialogs.Help_Dialog;
            return;
         when 'v' =>
            UI_Dialogs.Advisors_Dialog;
            return;
         when others =>
            null;
      end case;
      if U = No_Unit or else not G.Units (U).Alive then
         return;
      end if;
      case Ch is
         when 'b' =>
            if G.Units (U).Kind /= Settlers then
               Hint := To_Unbounded_String ("Only Settlers can found cities.");
            elsif Can_Found (U) then
               declare
                  X : constant Integer := G.Units (U).X;
                  Y : constant Integer := G.Units (U).Y;
               begin
                  Found_City (U);
                  Selected := No_Unit;
                  if City_At (X, Y) /= No_City then
                     Refresh;
                     UI_Dialogs.City_Dialog (City_At (X, Y));
                  end if;
               end;
            else
               Hint := To_Unbounded_String
                 ("Cannot found a city here (too close to another city?).");
            end if;
         when 'U' =>
            if Upgrade_Target (Human, G.Units (U).Kind) = G.Units (U).Kind
            then
               Hint := To_Unbounded_String ("No upgrade available.");
            elsif City_At (G.Units (U).X, G.Units (U).Y) = No_City then
               Hint := To_Unbounded_String ("Units can only upgrade in a city.");
            elsif not Can_Upgrade (U) then
               Hint := To_Unbounded_String
                 ("Upgrading costs" & Natural'Image (Upgrade_Cost (U))
                  & " gold.");
            elsif UI_Dialogs.Ask
              ("Upgrade " & Unit_Name (U) & " to "
               & Img (Unit_Table (Upgrade_Target (Human, G.Units (U).Kind))
                      .Name)
               & " for" & Natural'Image (Upgrade_Cost (U)) & " gold?")
            then
               Upgrade (U);
            end if;
         when 'e' =>
            if G.Units (U).Kind /= Caravan then
               Hint := To_Unbounded_String ("Only caravans can trade.");
            elsif City_At (G.Units (U).X, G.Units (U).Y) = No_City then
               Hint := To_Unbounded_String
                 ("Move the caravan into a city (at least 9 tiles from home"
                  & " for a trade route).");
            elsif not Caravan_Arrives
              (U, City_At (G.Units (U).X, G.Units (U).Y))
            then
               Hint := To_Unbounded_String
                 ("No trade route possible here (too close to home, "
                  & "already linked, or no free route slot).");
            end if;
         when 'f' =>
            Fortify (U);
         when 's' =>
            G.Units (U).Order := Sentry;
         when ' ' =>
            G.Units (U).Done := True;
         when 'r' =>
            if Can_Work (U, Build_Railroad) then
               Do_Work (Build_Railroad);
            else
               Do_Work (Build_Road);
            end if;
            return;
         when 'i' =>
            Do_Work (Build_Irrigation);
            return;
         when 'm' =>
            Do_Work (Build_Mine);
            return;
         when 'p' =>
            Do_Work (Clean_Up);
            return;
         when 'x' =>
            G.Units (U).Order := Explore;
            for I in 1 .. 4 loop
               exit when not G.Units (U).Alive or else G.Units (U).Moves <= 0;
               if not Explore_Step (U) then
                  if G.Units (U).Alive then
                     G.Units (U).Order := No_Order;
                     Hint := To_Unbounded_String ("Nothing left to explore.");
                     G.Units (U).Done := True;
                  end if;
                  exit;
               end if;
            end loop;
         when 'a' =>
            if G.Units (U).Kind = Settlers then
               G.Units (U).Order := Auto_Work;
               Auto_Work_Step (U);
            else
               Hint := To_Unbounded_String ("Only Settlers can be automated.");
            end if;
         when 'g' =>
            Goto_Mode := True;
            Hint := To_Unbounded_String ("Click on the destination.");
            Refresh;
            return;
         when 'D' =>
            if UI_Dialogs.Ask ("Disband " & Unit_Name (U) & "?") then
               Disband (U);
               Selected := No_Unit;
            end if;
         when 'u' =>
            declare
               Cur : Unit_Id := G.Map (G.Units (U).X, G.Units (U).Y).Units;
               First : Unit_Id := No_Unit;
            begin
               while Cur /= No_Unit loop
                  if G.Units (Cur).Owner = Human
                    and then (G.Units (Cur).Order = Sentry
                              or else G.Units (Cur).Order = Fortified)
                  then
                     G.Units (Cur).Order := No_Order;
                     if First = No_Unit and then not Is_Ship (Cur) then
                        First := Cur;
                     end if;
                  end if;
                  Cur := G.Units (Cur).Next;
               end loop;
               if First /= No_Unit then
                  Select_Unit (First);
               end if;
               Refresh;
               return;
            end;
         when 'l' =>
            declare
               Ship : constant Unit_Id :=
                 Free_Ship_At (Human, G.Units (U).X, G.Units (U).Y,
                               For_Air => Is_Air (U));
            begin
               if Is_Ship (U) or else Ship = No_Unit then
                  Hint := To_Unbounded_String
                    ((if Is_Air (U) then "No carrier with room here."
                      else "No ship with room here."));
               else
                  G.Units (U).Carried_By := Ship;
                  G.Units (U).Order := Sentry;
                  Hint := To_Unbounded_String ("Loaded on board.");
               end if;
            end;
         when others =>
            return;
      end case;
      After_Action;
   end Unit_Command;

   ------------------------------------------------------------------
   --  Input
   ------------------------------------------------------------------
   procedure Zoom (Dir : Integer) is
      Sizes : constant array (1 .. 6) of Integer := (16, 24, 32, 40, 52, 64);
      Cur   : Integer := 4;
   begin
      for I in Sizes'Range loop
         if Sizes (I) = Tile_Size then
            Cur := I;
         end if;
      end loop;
      Cur := Integer'Max (1, Integer'Min (Sizes'Last, Cur + Dir));
      Tile_Size := Sizes (Cur);
      Refresh;
   end Zoom;

   function Key_Press
     (Self : access Gtk_Widget_Record'Class; Event : Gdk_Event_Key)
      return Boolean
   is
      pragma Unreferenced (Self);
      K : constant Gdk_Key_Type := Event.Keyval;
   begin
      if not Game_Ready then
         return False;
      end if;
      if (Event.State and Control_Mask) /= 0 then
         return False;
      end if;
      if K = GDK_Up or else K = GDK_KP_Up or else K = GDK_KP_8 then
         Do_Move (0, -1);
      elsif K = GDK_Down or else K = GDK_KP_Down or else K = GDK_KP_2 then
         Do_Move (0, 1);
      elsif K = GDK_Left or else K = GDK_KP_Left or else K = GDK_KP_4 then
         Do_Move (-1, 0);
      elsif K = GDK_Right or else K = GDK_KP_Right or else K = GDK_KP_6 then
         Do_Move (1, 0);
      elsif K = GDK_Home or else K = GDK_KP_Home or else K = GDK_KP_7 then
         Do_Move (-1, -1);
      elsif K = GDK_Page_Up or else K = GDK_KP_Page_Up or else K = GDK_KP_9
      then
         Do_Move (1, -1);
      elsif K = GDK_End or else K = GDK_KP_End or else K = GDK_KP_1 then
         Do_Move (-1, 1);
      elsif K = GDK_Page_Down or else K = GDK_KP_Page_Down
        or else K = GDK_KP_3
      then
         Do_Move (1, 1);
      elsif K = GDK_Return or else K = GDK_KP_Enter then
         End_Turn;
      elsif K = GDK_numbersign then
         Grid_Item.Set_Active (not Grid_Item.Get_Active);
      elsif K = GDK_F5 then
         Do_Save (Game_Flow.Quicksave_Path);
      elsif K = GDK_F9 then
         Do_Load (Game_Flow.Quicksave_Path);
      elsif K = GDK_Escape then
         Goto_Mode := False;
         Hint := Null_Unbounded_String;
         Refresh;
      elsif K = GDK_plus or else K = GDK_equal or else K = GDK_KP_Add then
         Zoom (1);
      elsif K = GDK_minus or else K = GDK_KP_Subtract then
         Zoom (-1);
      elsif K = GDK_KP_5 or else K = GDK_KP_Begin then
         Unit_Command (' ');
      elsif K >= 16#20# and then K <= 16#7E# then
         Unit_Command (Character'Val (Integer (K)));
      else
         return False;
      end if;
      return True;
   exception
      when E : others =>
         UI_Dialogs.Report_Error (E, Popup => True);
         return True;
   end Key_Press;

   function Map_Button
     (Self : access Gtk_Widget_Record'Class; Event : Gdk_Event_Button)
      return Boolean
   is
      pragma Unreferenced (Self);
      X, Y : Integer;
   begin
      if not Game_Ready then
         return False;
      end if;
      Win.Grab_Focus;
      Screen_To_Tile (Event.X, Event.Y, X, Y);
      if not On_Map (Y) then
         return True;
      end if;
      if Event.The_Type /= Button_Press then
         return True;
      end if;
      Hint := Null_Unbounded_String;
      if Event.Button = 1 then
         if Goto_Mode then
            Goto_Mode := False;
            Set_Goto (Selected, X, Y);
            After_Action;
            return True;
         end if;
         if not Explored (Human, X, Y) then
            return True;
         end if;
         declare
            C : constant City_Id := G.Map (X, Y).City;
            Shift : constant Boolean := (Event.State and Shift_Mask) /= 0;
         begin
            if C /= No_City and then G.Cities (C).Owner = Human
              and then not Shift
            then
               UI_Dialogs.Activated_City := No_City;
               UI_Dialogs.City_Dialog (C);
               if UI_Dialogs.Activated_City /= No_City then
                  declare
                     Cur   : Unit_Id := G.Map (X, Y).Units;
                     First : Unit_Id := No_Unit;
                  begin
                     while Cur /= No_Unit loop
                        if G.Units (Cur).Owner = Human then
                           if G.Units (Cur).Order in Fortified | Sentry then
                              G.Units (Cur).Order := No_Order;
                           end if;
                           G.Units (Cur).Done := False;
                           if First = No_Unit and then G.Units (Cur).Moves > 0
                           then
                              First := Cur;
                           end if;
                        end if;
                        Cur := G.Units (Cur).Next;
                     end loop;
                     if First /= No_Unit then
                        Select_Unit (First);
                     end if;
                  end;
               end if;
               Refresh;
            elsif G.Map (X, Y).Units /= No_Unit
              and then G.Units (G.Map (X, Y).Units).Owner = Human
            then
               --  cycle through the stack
               declare
                  Pick : Unit_Id := G.Map (X, Y).Units;
               begin
                  if Selected /= No_Unit and then G.Units (Selected).Alive
                    and then G.Units (Selected).X = X
                    and then G.Units (Selected).Y = Y
                    and then G.Units (Selected).Next /= No_Unit
                  then
                     Pick := G.Units (Selected).Next;
                  end if;
                  if G.Units (Pick).Order in Fortified | Sentry then
                     G.Units (Pick).Order := No_Order;
                  end if;
                  G.Units (Pick).Done := False;
                  Select_Unit (Pick);
                  Refresh;
               end;
            end if;
         end;
      elsif Event.Button = 3 then
         if Selected /= No_Unit then
            Set_Goto (Selected, X, Y);
            After_Action;
         end if;
      elsif Event.Button = 2 then
         Center_On (X, Y);
         Refresh;
      end if;
      return True;
   exception
      when E : others =>
         UI_Dialogs.Report_Error (E, Popup => True);
         return True;
   end Map_Button;

   function Map_Motion
     (Self : access Gtk_Widget_Record'Class; Event : Gdk_Event_Motion)
      return Boolean
   is
      pragma Unreferenced (Self);
      X, Y : Integer;
   begin
      if not Game_Ready then
         return False;
      end if;
      Screen_To_Tile (Event.X, Event.Y, X, Y);
      if X /= Hover_X or else Y /= Hover_Y then
         Hover_X := X;
         Hover_Y := Y;
         if Goto_Mode then
            Update_Path;
         end if;
         Update_Tile_Info;
         Map_Area.Queue_Draw;
      end if;
      return True;
   end Map_Motion;

   function Map_Scroll
     (Self : access Gtk_Widget_Record'Class; Event : Gdk_Event_Scroll)
      return Boolean
   is
      pragma Unreferenced (Self);
   begin
      case Event.Direction is
         when Scroll_Up   => Zoom (1);
         when Scroll_Down => Zoom (-1);
         when Scroll_Smooth =>
            if Event.Delta_Y < 0.0 then
               Zoom (1);
            elsif Event.Delta_Y > 0.0 then
               Zoom (-1);
            end if;
         when others => null;
      end case;
      return True;
   end Map_Scroll;

   function Mini_Button
     (Self : access Gtk_Widget_Record'Class; Event : Gdk_Event_Button)
      return Boolean
   is
      pragma Unreferenced (Self);
   begin
      if Game_Ready then
         Center_On (Integer (Gdouble'Floor (Event.X / Mini_S)),
                    Integer (Gdouble'Floor (Event.Y / Mini_S)));
         Refresh;
      end if;
      return True;
   exception
      when E : others =>
         UI_Dialogs.Report_Error (E, Popup => True);
         return True;
   end Mini_Button;

   function Quit_Tick return Boolean is
   begin
      Gtk.Main.Main_Quit;
      return False;
   end Quit_Tick;

   function Test_Dialog_Tick return Boolean is
      What : constant String :=
        Ada.Environment_Variables.Value ("CIV_TESTDIALOG");
   begin
      if What = "city" and then Capital (Human) /= No_City then
         UI_Dialogs.City_Dialog (Capital (Human));
      elsif What = "research" then
         UI_Dialogs.Research_Dialog;
      elsif What = "civs" then
         UI_Dialogs.Civ_Report;
      elsif What = "tree" then
         UI_Dialogs.Tech_Tree_Dialog;
      elsif What = "history" then
         UI_Dialogs.History_Dialog;
      elsif What = "demo" then
         UI_Dialogs.Demographics_Dialog;
      elsif What = "advisors" then
         UI_Dialogs.Advisors_Dialog;
      end if;
      return False;
   end Test_Dialog_Tick;

   function Blink_Tick return Boolean is
   begin
      if Game_Ready and then Selected /= No_Unit then
         Blink_Off := not Blink_Off;
         Map_Area.Queue_Draw;
      else
         Blink_Off := False;
      end if;
      return True;
   end Blink_Tick;

   ------------------------------------------------------------------
   --  Menus
   ------------------------------------------------------------------
   procedure M_New (Self : access Gtk_Menu_Item_Record'Class) is
      pragma Unreferenced (Self);
   begin
      if not Game_Ready
        or else UI_Dialogs.Ask ("Abandon the current game?")
      then
         New_Game_Flow;
      end if;
   end M_New;

   procedure Do_Save (Path : String) is
   begin
      if not Game_Ready or else Path = "" then
         return;
      end if;
      if Game_Flow.Save_Game (Path) then
         Hint := To_Unbounded_String ("Game saved.");
         Message (Human, "Game saved to " & Path);
      else
         UI_Dialogs.Info ("Could not save the game to " & Path & ".");
      end if;
      Refresh;
   end Do_Save;

   procedure Do_Load (Path : String) is
   begin
      if Path = "" then
         return;
      end if;
      if Game_Flow.Load_Game (Path) then
         UI_Dialogs.Reset_Game_Session;
         Game_Ready := True;
         Selected := No_Unit;
         Pending.Clear;
         declare
            Cap : constant City_Id := Capital (Human);
         begin
            if Cap /= No_City then
               Center_On (G.Cities (Cap).X, G.Cities (Cap).Y);
            end if;
         end;
         Select_Next;
         Refresh;
      else
         UI_Dialogs.Info ("Could not load " & Path & ".");
      end if;
   end Do_Load;

   function Suggested_Name return String is
      Y : constant String := Year_String (G.Turn);
      R : String := Civ_Name (Human) & "_" & Y;
   begin
      for C of R loop
         if C = ' ' then
            C := '_';
         end if;
      end loop;
      return R & ".sav";
   end Suggested_Name;

   procedure M_Save (Self : access Gtk_Menu_Item_Record'Class) is
      pragma Unreferenced (Self);
   begin
      if Game_Ready then
         Do_Save (UI_Dialogs.Choose_Save_File (True, Suggested_Name));
      end if;
   end M_Save;

   procedure M_Load (Self : access Gtk_Menu_Item_Record'Class) is
      pragma Unreferenced (Self);
   begin
      Do_Load (UI_Dialogs.Choose_Save_File (False));
   end M_Load;

   procedure M_Quick_Save (Self : access Gtk_Menu_Item_Record'Class) is
      pragma Unreferenced (Self);
   begin
      Do_Save (Game_Flow.Quicksave_Path);
   end M_Quick_Save;

   procedure M_Quick_Load (Self : access Gtk_Menu_Item_Record'Class) is
      pragma Unreferenced (Self);
   begin
      Do_Load (Game_Flow.Quicksave_Path);
   end M_Quick_Load;

   procedure M_Load_Auto (Self : access Gtk_Menu_Item_Record'Class) is
      pragma Unreferenced (Self);
   begin
      Do_Load (Game_Flow.Autosave_Path);
   end M_Load_Auto;

   procedure M_Quit (Self : access Gtk_Menu_Item_Record'Class) is
      pragma Unreferenced (Self);
   begin
      Gtk.Main.Main_Quit;
   end M_Quit;

   procedure M_Tax (Self : access Gtk_Menu_Item_Record'Class) is
      pragma Unreferenced (Self);
   begin
      if Game_Ready then
         UI_Dialogs.Tax_Dialog;
      end if;
   end M_Tax;

   procedure M_Research (Self : access Gtk_Menu_Item_Record'Class) is
      pragma Unreferenced (Self);
   begin
      if Game_Ready then
         UI_Dialogs.Research_Dialog;
      end if;
   end M_Research;

   procedure M_Revolution (Self : access Gtk_Menu_Item_Record'Class) is
      pragma Unreferenced (Self);
   begin
      if Game_Ready then
         UI_Dialogs.Revolution_Dialog;
      end if;
   end M_Revolution;

   procedure M_Diplomacy (Self : access Gtk_Menu_Item_Record'Class) is
      pragma Unreferenced (Self);
   begin
      if Game_Ready then
         UI_Dialogs.Diplomacy_Dialog;
      end if;
   end M_Diplomacy;

   procedure M_Cities (Self : access Gtk_Menu_Item_Record'Class) is
      pragma Unreferenced (Self);
   begin
      if Game_Ready then
         UI_Dialogs.Cities_Report;
      end if;
   end M_Cities;

   procedure M_Civs (Self : access Gtk_Menu_Item_Record'Class) is
      pragma Unreferenced (Self);
   begin
      if Game_Ready then
         UI_Dialogs.Civ_Report;
      end if;
   end M_Civs;

   procedure M_Tree (Self : access Gtk_Menu_Item_Record'Class) is
      pragma Unreferenced (Self);
   begin
      if Game_Ready then
         UI_Dialogs.Tech_Tree_Dialog;
      end if;
   end M_Tree;

   procedure M_History (Self : access Gtk_Menu_Item_Record'Class) is
      pragma Unreferenced (Self);
   begin
      if Game_Ready then
         UI_Dialogs.History_Dialog;
      end if;
   end M_History;

   procedure M_Demographics (Self : access Gtk_Menu_Item_Record'Class) is
      pragma Unreferenced (Self);
   begin
      if Game_Ready then
         UI_Dialogs.Demographics_Dialog;
      end if;
   end M_Demographics;

   procedure M_Advisors (Self : access Gtk_Menu_Item_Record'Class) is
      pragma Unreferenced (Self);
   begin
      if Game_Ready then
         UI_Dialogs.Advisors_Dialog;
      end if;
   end M_Advisors;

   procedure M_Help (Self : access Gtk_Menu_Item_Record'Class) is
      pragma Unreferenced (Self);
   begin
      UI_Dialogs.Help_Dialog;
   end M_Help;

   procedure M_Grid (Self : access Gtk_Check_Menu_Item_Record'Class) is
   begin
      Show_Grid := Self.Get_Active;
      Refresh;
   end M_Grid;

   procedure M_Auto_End (Self : access Gtk_Check_Menu_Item_Record'Class) is
   begin
      Auto_End := Self.Get_Active;
   end M_Auto_End;

   procedure M_Sound (Self : access Gtk_Check_Menu_Item_Record'Class) is
   begin
      Sound.Enabled := Self.Get_Active;
   end M_Sound;

   function Diplomat_CB (U : Unit_Id; C : City_Id) return Natural is
   begin
      return UI_Dialogs.Diplomat_Dialog (U, C);
   end Diplomat_CB;

   function Caravan_CB
     (U : Unit_Id; C : City_Id; Can_Route, Can_Wonder : Boolean)
      return Natural is
   begin
      return UI_Dialogs.Caravan_Dialog (U, C, Can_Route, Can_Wonder);
   end Caravan_CB;

   procedure End_Clicked (Self : access Gtk_Button_Record'Class) is
      pragma Unreferenced (Self);
   begin
      End_Turn;
   end End_Clicked;

   procedure Quit_Window (Self : access Gtk_Widget_Record'Class) is
      pragma Unreferenced (Self);
   begin
      Gtk.Main.Main_Quit;
   end Quit_Window;

   procedure Add_Item
     (Menu : Gtk_Menu; Label : String; CB : Cb_Gtk_Menu_Item_Void)
   is
      Item : Gtk_Menu_Item;
   begin
      Gtk_New_With_Mnemonic (Item, Label);
      Item.On_Activate (CB);
      Menu.Append (Item);
   end Add_Item;

   function Add_Menu (Bar : Gtk_Menu_Bar; Label : String) return Gtk_Menu is
      Item : Gtk_Menu_Item;
      Menu : Gtk_Menu;
   begin
      Gtk_New_With_Mnemonic (Item, Label);
      Gtk_New (Menu);
      Item.Set_Submenu (Menu);
      Bar.Append (Item);
      return Menu;
   end Add_Menu;

   procedure On_Dialog_Change is
   begin
      Refresh;
   end On_Dialog_Change;

   ------------------------------------------------------------------
   procedure Run is
      Main_Box : Gtk_Vbox;
      HBox     : Gtk_Hbox;
      Side     : Gtk_Vbox;
      Bar      : Gtk_Menu_Bar;
      Menu     : Gtk_Menu;
      Frame    : Gtk_Frame;
      SW       : Gtk_Scrolled_Window;
      Help_Lbl : Gtk_Label;
      Timer    : Glib.Main.G_Source_Id;
      pragma Unreferenced (Timer);

      function Side_Label return Gtk_Label is
         L : Gtk_Label;
      begin
         Gtk_New (L, "");
         L.Set_Halign (Align_Start);
         L.Set_Valign (Align_Start);
         L.Set_Line_Wrap (True);
         L.Set_Max_Width_Chars (40);
         L.Set_Width_Chars (40);
         pragma Warnings (Off);
         L.Set_Alignment (0.0, 0.0);
         pragma Warnings (On);
         return L;
      end Side_Label;
   begin
      Gtk.Main.Init;
      Gtk_New (Win);
      Win.Set_Title ("Ada Empires");
      Win.Set_Default_Size (1360, 860);
      Win.On_Destroy (Quit_Window'Access);
      Win.On_Key_Press_Event (Key_Press'Access);

      UI_Dialogs.Main_Window := Win;
      UI_Dialogs.On_Change := On_Dialog_Change'Access;
      Logic.Ask_Human := Ask_CB'Access;
      Logic.Notify_Human := Notify_CB'Access;
      Logic.Caravan_Choice := Caravan_CB'Access;
      Logic.Diplomat_Choice := Diplomat_CB'Access;
      if not Ada.Environment_Variables.Exists ("CIV_AUTOSTART") then
         Sound.Init;
      end if;

      Gtk_New_Vbox (Main_Box, False, 0);
      Win.Add (Main_Box);

      Gtk_New (Bar);
      Main_Box.Pack_Start (Bar, False, False, 0);
      Menu := Add_Menu (Bar, "_Game");
      Add_Item (Menu, "_New game", M_New'Access);
      Add_Item (Menu, "_Save game...", M_Save'Access);
      Add_Item (Menu, "_Load game...", M_Load'Access);
      Add_Item (Menu, "Quick save (F5)", M_Quick_Save'Access);
      Add_Item (Menu, "Quick load (F9)", M_Quick_Load'Access);
      Add_Item (Menu, "Load _autosave", M_Load_Auto'Access);
      declare
         Snd : Gtk_Check_Menu_Item;
      begin
         Gtk_New_With_Mnemonic (Snd, "S_ound effects");
         Snd.Set_Active (Sound.Available);
         Snd.Set_Sensitive (Sound.Available);
         Sound.Enabled := Sound.Available;
         Snd.On_Toggled (M_Sound'Access);
         Menu.Append (Snd);
         Gtk_New_With_Mnemonic (Grid_Item, "Show _grid (#)");
         Grid_Item.On_Toggled (M_Grid'Access);
         Menu.Append (Grid_Item);
         Gtk_New_With_Mnemonic (Snd, "Auto _end turn");
         Snd.On_Toggled (M_Auto_End'Access);
         Menu.Append (Snd);
      end;
      Add_Item (Menu, "_Quit", M_Quit'Access);
      Menu := Add_Menu (Bar, "_Civilization");
      Add_Item (Menu, "_Tax rates...", M_Tax'Access);
      Add_Item (Menu, "_Research...", M_Research'Access);
      Add_Item (Menu, "Re_volution...", M_Revolution'Access);
      Add_Item (Menu, "_Diplomacy...", M_Diplomacy'Access);
      Menu := Add_Menu (Bar, "_Reports");
      Add_Item (Menu, "_Cities", M_Cities'Access);
      Add_Item (Menu, "C_ivilizations and wonders", M_Civs'Access);
      Add_Item (Menu, "_Technology tree", M_Tree'Access);
      Add_Item (Menu, "_History", M_History'Access);
      Add_Item (Menu, "_Demographics", M_Demographics'Access);
      Add_Item (Menu, "_Advisors (V)", M_Advisors'Access);
      Menu := Add_Menu (Bar, "_Help");
      Add_Item (Menu, "_Keys and tips", M_Help'Access);

      Gtk_New_Hbox (HBox, False, 4);
      Main_Box.Pack_Start (HBox, True, True, 0);

      Gtk_New (Map_Area);
      Map_Area.Set_Size_Request (640, 480);
      Map_Area.Add_Events (Button_Press_Mask or Pointer_Motion_Mask
                           or Scroll_Mask);
      Map_Area.On_Draw (Map_Draw'Access);
      Map_Area.On_Button_Press_Event (Map_Button'Access);
      Map_Area.On_Motion_Notify_Event (Map_Motion'Access);
      Map_Area.On_Scroll_Event (Map_Scroll'Access);
      HBox.Pack_Start (Map_Area, True, True, 0);

      Gtk_New_Vbox (Side, False, 6);
      Side.Set_Border_Width (6);
      HBox.Pack_Start (Side, False, False, 0);

      Gtk_New (Frame);
      Gtk_New (Mini_Area);
      Mini_Area.Set_Size_Request (Max_W * Mini_Scale, Max_H * Mini_Scale);
      Mini_Area.Add_Events (Button_Press_Mask);
      Mini_Area.On_Draw (Mini_Draw'Access);
      Mini_Area.On_Button_Press_Event (Mini_Button'Access);
      Frame.Add (Mini_Area);
      Frame.Set_Halign (Align_Start);
      Side.Pack_Start (Frame, False, False, 0);

      Status_Lbl := Side_Label;
      Side.Pack_Start (Status_Lbl, False, False, 0);
      Gtk_New (End_Btn, "End Turn (Enter)");
      End_Btn.Set_Can_Focus (False);
      End_Btn.On_Clicked (End_Clicked'Access);
      Side.Pack_Start (End_Btn, False, False, 0);
      Unit_Lbl := Side_Label;
      Side.Pack_Start (Unit_Lbl, False, False, 0);
      Tile_Lbl := Side_Label;
      Side.Pack_Start (Tile_Lbl, False, False, 0);

      Gtk_New (SW);
      SW.Set_Policy (Policy_Never, Policy_Automatic);
      Msg_Lbl := Side_Label;
      SW.Add (Msg_Lbl);
      Side.Pack_Start (SW, True, True, 0);

      Help_Lbl := Side_Label;
      Help_Lbl.Set_Markup
        ("<small>Move: arrows/keypad.  B city  F fortify  R road  "
         & "I irrigate  M mine  A auto  X explore  G goto  Space skip  "
         & "Enter end turn.  H help.</small>");
      Side.Pack_Start (Help_Lbl, False, False, 0);

      Win.Show_All;
      Timer := Glib.Main.Timeout_Add (350, Blink_Tick'Access);

      if Ada.Environment_Variables.Exists ("CIV_AUTOSTART") then
         --  test hook: start a game directly and quit after a while
         Game_Flow.Autosave_Enabled := False;
         declare
            Opt : Setup.Game_Options;
         begin
            if Ada.Environment_Variables.Exists ("CIV_TESTSEED") then
               Opt.Seed := Integer'Value
                 (Ada.Environment_Variables.Value ("CIV_TESTSEED"));
            else
               Opt.Seed := 77;
            end if;
            if Ada.Environment_Variables.Exists ("CIV_TESTSMALL") then
               Opt.Size := Setup.Small;
            end if;
            Setup.New_Game (Opt);
         end;
         if Ada.Environment_Variables.Exists ("CIV_TESTGRID") then
            Grid_Item.Set_Active (True);
         end if;
         G.Players (Human).Researching := Alphabet;
         Game_Ready := True;
         for U in Unit_Index loop
            if G.Units (U).Alive and then G.Units (U).Owner = Human then
               Center_On (G.Units (U).X, G.Units (U).Y);
               exit;
            end if;
         end loop;
         if Ada.Environment_Variables.Exists ("CIV_TESTDIALOG") then
            declare
               Test_Turns : constant Natural :=
                 (if Ada.Environment_Variables.Exists ("CIV_TESTTURNS")
                  then Natural'Value
                    (Ada.Environment_Variables.Value ("CIV_TESTTURNS"))
                  else 60);
            begin
               --  found a city, let the world develop, then show a dialog
               for U in Unit_Index loop
                  if G.Units (U).Alive and then G.Units (U).Owner = Human
                    and then G.Units (U).Kind = Settlers
                  then
                     Found_City (U);
                     exit;
                  end if;
               end loop;
               Logic.Ask_Human := null;      --  no questions while fast-forwarding
               for T in 1 .. Test_Turns loop
                  if Ada.Environment_Variables.Exists ("CIV_TESTAI") then
                     AI.Play_Turn (Human);   --  let the AI play us (screenshots)
                  end if;
                  for U in Unit_Index loop
                     if G.Units (U).Alive and then G.Units (U).Owner = Human
                       and then G.Units (U).Kind = Settlers
                       and then not Ada.Environment_Variables.Exists
                         ("CIV_TESTAI")
                     then
                        G.Units (U).Order := Auto_Work;
                     end if;
                  end loop;
                  Game_Flow.End_Human_Turn;
                  if G.Players (Human).Researching = No_Tech then
                     G.Players (Human).Researching := Bronze_Working;
                     for Tc in Real_Tech loop
                        if Can_Research (Human, Tc) then
                           G.Players (Human).Researching := Tc;
                        end if;
                     end loop;
                  end if;
               end loop;
               Pending.Clear;
               if Capital (Human) /= No_City then
                  Center_On (G.Cities (Capital (Human)).X,
                             G.Cities (Capital (Human)).Y);
               end if;
               Logic.Ask_Human := Ask_CB'Access;
               Timer := Glib.Main.Timeout_Add (800, Test_Dialog_Tick'Access);
            end;
         end if;
         Start_Human_Turn;
         Timer := Glib.Main.Timeout_Add
           (Guint'Value (Ada.Environment_Variables.Value ("CIV_AUTOSTART")),
            Quit_Tick'Access);
      else
         New_Game_Flow;
      end if;
      if Game_Ready then
         Gtk.Main.Main;
      end if;
   end Run;

end UI;
