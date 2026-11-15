-- ***************************************************************************
--                          Ada Empires - UI_Dialogs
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
with Ada.Numerics;
with Ada.Text_IO;
with Glib; use Glib;
with Cairo;
with Gdk.Event;
with Gtk.Box; use Gtk.Box;
with Gtk.Button; use Gtk.Button;
with Gtk.Combo_Box;
with Gtk.Combo_Box_Text; use Gtk.Combo_Box_Text;
with Gtk.Dialog; use Gtk.Dialog;
with Gtk.Drawing_Area; use Gtk.Drawing_Area;
with Gtk.Enums; use Gtk.Enums;
with Gtk.File_Chooser;
with Gtk.File_Chooser_Dialog; use Gtk.File_Chooser_Dialog;
with Gtk.File_Filter; use Gtk.File_Filter;
with Gtk.Frame; use Gtk.Frame;
with Gtk.Grid; use Gtk.Grid;
with Game_Flow;
with Gtk.Label; use Gtk.Label;
with Gtk.Message_Dialog; use Gtk.Message_Dialog;
with Gtk.Scrolled_Window; use Gtk.Scrolled_Window;
with Gtk.Spin_Button; use Gtk.Spin_Button;
with Gtk.Widget; use Gtk.Widget;
with Rules; use Rules;
with World; use World;
with Logic; use Logic;
with Render;
with AI;
with Advisors;

package body UI_Dialogs is

   NL : constant String := (1 => ASCII.LF);

   procedure Changed is
   begin
      if On_Change /= null then
         On_Change.all;
      end if;
   end Changed;

   function New_Dialog (Title : String) return Gtk_Dialog is
      D : Gtk_Dialog;
   begin
      Gtk_New (D, Title, Main_Window, Modal or Destroy_With_Parent);
      D.Set_Border_Width (8);
      return D;
   end New_Dialog;

   function Make_Label (Text : String; Markup : Boolean := False)
     return Gtk_Label
   is
      L : Gtk_Label;
   begin
      Gtk_New (L, "");
      if Markup then
         L.Set_Markup (Text);
      else
         L.Set_Text (Text);
      end if;
      L.Set_Halign (Align_Start);
      L.Set_Valign (Align_Start);
      L.Set_Line_Wrap (True);
      L.Set_Selectable (False);
      pragma Warnings (Off);
      L.Set_Alignment (0.0, 0.0);
      pragma Warnings (On);
      return L;
   end Make_Label;

   --  One round of talks per civilization per turn.
   Talked_Turn : array (Player_Index) of Integer := (others => -1);

   procedure Reset_Game_Session is
   begin
      Talked_Turn := (others => -1);
   end Reset_Game_Session;

   procedure Info (Text : String) is
      D : Gtk_Message_Dialog;
      R : Gtk_Response_Type;
      pragma Unreferenced (R);
   begin
      Gtk_New (D, Main_Window, Modal, Message_Info, Buttons_Ok, Text);
      R := D.Run;
      D.Destroy;
   end Info;

   function Choose_Save_File (For_Save : Boolean; Suggested : String := "")
     return String
   is
      D      : Gtk_File_Chooser_Dialog;
      Filter : Gtk_File_Filter;
      W      : Gtk_Widget;
      R      : Gtk_Response_Type;
      Ok     : Boolean;
      pragma Unreferenced (W, Ok);
   begin
      Gtk_New (D, (if For_Save then "Save Game" else "Load Game"),
               Main_Window,
               (if For_Save then Gtk.File_Chooser.Action_Save
                else Gtk.File_Chooser.Action_Open));
      W := D.Add_Button ("Cancel", Gtk_Response_Cancel);
      W := D.Add_Button ((if For_Save then "Save" else "Load"),
                         Gtk_Response_Accept);
      D.Set_Default_Response (Gtk_Response_Accept);
      Gtk_New (Filter);
      Filter.Set_Name ("Saved games (*.sav)");
      Filter.Add_Pattern ("*.sav");
      D.Add_Filter (Filter);
      Ok := D.Set_Current_Folder (Game_Flow.Save_Dir);
      if For_Save then
         D.Set_Do_Overwrite_Confirmation (True);
         D.Set_Current_Name (Suggested);
      end if;
      R := D.Run;
      if R = Gtk_Response_Accept then
         declare
            Name : constant String := D.Get_Filename;
         begin
            D.Destroy;
            if For_Save and then Name'Length > 0
              and then (Name'Length < 4
                        or else Name (Name'Last - 3 .. Name'Last) /= ".sav")
            then
               return Name & ".sav";
            end if;
            return Name;
         end;
      end if;
      D.Destroy;
      return "";
   end Choose_Save_File;

   Errors_Shown : Natural := 0;

   procedure Report_Error (E : Ada.Exceptions.Exception_Occurrence;
                           Popup : Boolean := True) is
      Text : constant String := Ada.Exceptions.Exception_Information (E);
   begin
      Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error,
                            "Ada Empires internal error: " & Text);
      Message (Human, "Internal error: " & Ada.Exceptions.Exception_Name (E));
      if Popup and then Errors_Shown < 3 then
         Errors_Shown := Errors_Shown + 1;
         Info ("Something went wrong inside the game:" & NL & NL & Text
               & NL & "The game will try to continue. Your autosave is in "
               & Game_Flow.Save_Dir & ".");
      end if;
   exception
      when others =>
         null;
   end Report_Error;

   function Ask (Text : String) return Boolean is
      D : Gtk_Message_Dialog;
      R : Gtk_Response_Type;
   begin
      Gtk_New (D, Main_Window, Modal, Message_Question, Buttons_Yes_No, Text);
      R := D.Run;
      D.Destroy;
      return R = Gtk_Response_Yes;
   end Ask;

   procedure Add_Close (D : Gtk_Dialog; Text : String := "Close") is
      W : Gtk_Widget;
      pragma Unreferenced (W);
   begin
      W := D.Add_Button (Text, Gtk_Response_Close);
   end Add_Close;

   ------------------------------------------------------------------
   --  New game
   ------------------------------------------------------------------
   function New_Game_Dialog (Opt : out Setup.Game_Options) return Boolean
   is
      D     : constant Gtk_Dialog := New_Dialog ("New Game");
      Box   : constant Gtk_Box := D.Get_Content_Area;
      Civs  : Gtk_Combo_Box_Text;
      Diff  : Gtk_Combo_Box_Text;
      Size  : Gtk_Combo_Box_Text;
      Land  : Gtk_Combo_Box_Text;
      Style : Gtk_Combo_Box_Text;
      Barb  : Gtk_Combo_Box_Text;
      Opp   : Gtk_Spin_Button;
      W     : Gtk_Widget;
      R     : Gtk_Response_Type;
      Ok    : Boolean := False;
      pragma Unreferenced (W);

      function Combo (Label : String; A, B, C : String; Active : Gint)
        return Gtk_Combo_Box_Text
      is
         Row : Gtk_Hbox;
         Cmb : Gtk_Combo_Box_Text;
         L   : constant Gtk_Label := Make_Label (Label);
      begin
         Gtk_New_Hbox (Row, False, 8);
         L.Set_Size_Request (140, -1);
         Row.Pack_Start (L, False, False, 0);
         Gtk_New (Cmb);
         Cmb.Append_Text (A);
         Cmb.Append_Text (B);
         if C /= "" then
            Cmb.Append_Text (C);
         end if;
         Cmb.Set_Active (Active);
         Row.Pack_Start (Cmb, True, True, 0);
         Box.Pack_Start (Row, False, False, 2);
         return Cmb;
      end Combo;
   begin
      Opt := (others => <>);
      Box.Pack_Start (Make_Label
        ("<big><b>A new civilization</b></big>" & NL
         & "Build cities, research technologies and conquer the world.",
         Markup => True), False, False, 6);
      Box.Pack_Start (Make_Label ("Your civilization:"), False, False, 2);
      Gtk_New (Civs);
      for I in Civ_Index loop
         Civs.Append_Text (Img (Civ (I).Name));
      end loop;
      Civs.Set_Active (0);
      Box.Pack_Start (Civs, False, False, 2);
      Box.Pack_Start (Make_Label ("Computer opponents:"), False, False, 2);
      Gtk_New (Opp, 1.0, Gdouble (Max_Players - 1), 1.0);
      Opp.Set_Value (4.0);
      Box.Pack_Start (Opp, False, False, 2);
      Box.Pack_Start (Make_Label ("Difficulty:"), False, False, 2);
      Gtk_New (Diff);
      Diff.Append_Text ("Chieftain (easy)");
      Diff.Append_Text ("Warlord (normal)");
      Diff.Append_Text ("Emperor (hard)");
      Diff.Set_Active (1);
      Box.Pack_Start (Diff, False, False, 2);
      Box.Pack_Start (Make_Label ("<b>World</b>", Markup => True),
                      False, False, 6);
      Size  := Combo ("Map size:", "Small (60x40)", "Normal (80x50)",
                      "Large (100x62)", 1);
      Land  := Combo ("Land:", "Sparse", "Average", "Abundant", 1);
      Style := Combo ("Shape:", "Continents", "Islands", "Pangaea", 0);
      Barb  := Combo ("Barbarians:", "Off", "On", "", 1);
      W := D.Add_Button ("Quit", Gtk_Response_Cancel);
      W := D.Add_Button ("Start", Gtk_Response_OK);
      D.Set_Default_Response (Gtk_Response_OK);
      D.Show_All;
      R := D.Run;
      if R = Gtk_Response_OK then
         Ok := True;
         Opt.Human_Civ := Integer (Civs.Get_Active) + 1;
         Opt.Num_AI := Positive (Opp.Get_Value_As_Int);
         Opt.Difficulty := Natural (Diff.Get_Active);
         Opt.Size := Setup.Map_Size'Val (Size.Get_Active);
         Opt.Land := Setup.Land_Amount'Val (Land.Get_Active);
         Opt.Style := Setup.Map_Style'Val (Style.Get_Active);
         Opt.Barbarians := Barb.Get_Active = 1;
      end if;
      D.Destroy;
      return Ok;
   end New_Game_Dialog;

   function Diplomat_Dialog (U : Unit_Id; C : City_Id) return Natural is
      D    : constant Gtk_Dialog := New_Dialog ("Your " & Unit_Name (U));
      W    : Gtk_Widget;
      R    : Gtk_Response_Type;
      Odds : constant Natural := Spy_Odds (U, C);
      Q    : constant Player_Index := G.Cities (C).Owner;
      Any  : Boolean := False;
      pragma Unreferenced (W);

      procedure Offer (A : Spy_Action; Text : String) is
      begin
         if Can_Spy (U, C, A) then
            W := D.Add_Button (Text, Gtk_Response_Type (Spy_Action'Pos (A)
                                                         + 1));
            Any := True;
         end if;
      end Offer;
   begin
      D.Get_Content_Area.Pack_Start (Make_Label
        ("Your " & Unit_Name (U) & " has reached " & City_Name (C)
         & " (" & Civ_Name (Q) & ", size " & Img (G.Cities (C).Size)
         & "). What is the mission?" & NL & NL
         & "Risky missions succeed about" & Natural'Image (Odds)
         & "% of the time and anger the "
         & Civ_Name (Q) & " (they may declare war)."
         & (if G.Cities (C).Buildings (Palace)
            then NL & "A capital cannot be incited to revolt." else "")),
         False, False, 6);
      D.Set_Default_Size (520, -1);
      Offer (Act_Embassy, "Establish embassy");
      Offer (Act_Investigate, "Investigate city");
      Offer (Act_Steal, "Steal technology");
      Offer (Act_Sabotage, "Sabotage");
      if not G.Cities (C).Buildings (Palace) then
         if Can_Spy (U, C, Act_Incite) then
            Offer (Act_Incite, "Incite revolt ("
                   & Img (Incite_Cost (C)) & " gold)");
         else
            D.Get_Content_Area.Pack_Start (Make_Label
              ("Inciting a revolt would cost " & Img (Incite_Cost (C))
               & " gold; you have " & Img (G.Players (Human).Gold) & "."),
              False, False, 2);
         end if;
      end if;
      if not Any then
         D.Get_Content_Area.Pack_Start (Make_Label
           ("There is nothing more to do here."), False, False, 2);
      end if;
      W := D.Add_Button ("Cancel", Gtk_Response_Cancel);
      D.Show_All;
      R := D.Run;
      D.Destroy;
      if R >= 1 and then R <= Spy_Action'Pos (Spy_Action'Last) + 1 then
         return Natural (R);
      end if;
      return 0;
   end Diplomat_Dialog;

   function Caravan_Dialog
     (U : Unit_Id; C : City_Id; Can_Route, Can_Wonder : Boolean)
      return Natural
   is
      D : constant Gtk_Dialog := New_Dialog ("Caravan");
      W : Gtk_Widget;
      R : Gtk_Response_Type;
      pragma Unreferenced (W);
   begin
      D.Get_Content_Area.Pack_Start (Make_Label
        ("Your caravan from " & City_Name (G.Units (U).Home)
         & " has arrived in " & City_Name (C) & "."
         & (if Can_Route then
              NL & NL & "A trade route would bring"
              & Integer'Image (Route_Bonus (U, C))
              & " gold and bulbs now, and +"
              & Img (Route_Trade (G.Units (U).Home, C))
              & " trade every turn in " & City_Name (G.Units (U).Home) & "."
            else "")
         & (if Can_Wonder then
              NL & NL & "It can add " & Img (Rules.Unit_Table (Caravan).Cost)
              & " shields to " & Prod_Name (G.Cities (C).Prod) & "."
            else "")), False, False, 6);
      if Can_Route then
         W := D.Add_Button ("Establish trade route", 1);
      end if;
      if Can_Wonder then
         W := D.Add_Button ("Help build wonder", 2);
      end if;
      W := D.Add_Button ("Keep moving", Gtk_Response_Cancel);
      D.Show_All;
      R := D.Run;
      D.Destroy;
      if R = 1 or else R = 2 then
         return Natural (R);
      end if;
      return 0;
   end Caravan_Dialog;

   ------------------------------------------------------------------
   --  City screen
   ------------------------------------------------------------------
   Cur_City    : City_Id := No_City;
   City_Info   : Gtk_Label;
   Prod_Label  : Gtk_Label;
   Bld_Label   : Gtk_Label;
   Units_Label : Gtk_Label;
   Buy_Button  : Gtk_Button;
   Prod_Combo  : Gtk_Combo_Box_Text;
   Queue_Combo : Gtk_Combo_Box_Text;
   Queue_Label : Gtk_Label;
   Focus_Combo : Gtk_Combo_Box_Text;
   City_Map    : Gtk_Drawing_Area;
   Updating    : Boolean := False;
   Max_Choices : constant := 80;
   Choices     : array (1 .. Max_Choices) of Production;
   Num_Choices : Natural := 0;
   City_Ts     : constant := 48;

   function Turns_Text (N : Integer) return String is
   begin
      if N < 0 then
         return "never";
      elsif N = 1 then
         return "1 turn";
      else
         return Img (N) & " turns";
      end if;
   end Turns_Text;

   function Routes_Text return String is
      CR : City_Rec renames G.Cities (Cur_City);
      T  : Unbounded_String;
   begin
      for R of CR.Routes loop
         if R /= No_City and then G.Cities (R).Alive then
            if Length (T) > 0 then
               Append (T, ", ");
            end if;
            Append (T, City_Name (R) & " +"
                    & Img (Route_Trade (Cur_City, R)));
         end if;
      end loop;
      if Length (T) = 0 then
         return "";
      end if;
      return "<b>Trade routes:</b> " & To_String (T) & NL;
   end Routes_Text;

   procedure Refresh_City is
      C  : constant City_Id := Cur_City;
      CR : City_Rec renames G.Cities (C);
      S  : constant City_Stats := Compute (C);
      Cost : constant Positive := Prod_Cost (C, CR.Prod);
      BC : constant Natural := Buy_Cost (C);
      B  : Unbounded_String;
      U  : Unbounded_String;
      Cur : Unit_Id;
   begin
      City_Info.Set_Markup
        ("<big><b>" & City_Name (C) & "</b></big>   size " & Img (CR.Size)
         & (if CR.Buildings (Palace) then "  (capital)" else "") & NL & NL
         & "<b>Food</b>  " & Img (S.Food) & "  (eat " & Img (S.Food_Upkeep)
         & ")  surplus " & Img (S.Food_Surplus) & NL
         & "   stored " & Img (CR.Food) & "/" & Img (Food_Box (CR.Size))
         & (if CR.Size >= Max_Size (C) then "  - needs Aqueduct"
            else "  - grows in " & Turns_Text (Turns_To_Grow (C))) & NL
         & "<b>Shields</b>  " & Img (S.Shields) & "  (upkeep "
         & Img (S.Shield_Upkeep) & ")  surplus " & Img (S.Shield_Surplus) & NL
         & "<b>Trade</b>  " & Img (S.Trade) & "  (corruption "
         & Img (S.Corruption) & ")" & NL
         & "   tax " & Img (S.Tax) & "  lux " & Img (S.Lux) & "  science "
         & Img (S.Sci) & "  (buildings cost " & Img (S.Building_Upkeep)
         & ")" & NL & NL
         & "<b>Citizens</b>  happy " & Img (S.Happy) & ", content "
         & Img (S.Content) & ", unhappy " & Img (S.Unhappy)
         & ", entertainers " & Img (S.Entertainers) & NL
         & (if S.Disorder then
              "<span foreground='red'><b>CIVIL DISORDER!</b></span>" & NL
            else "")
         & Routes_Text
         & "<small>" & (if CR.Manual then "Tiles chosen by hand. "
                        else "Tiles chosen automatically. ")
         & "Click a tile to work it or free it; click the city"
         & " centre for automatic.</small>");
      Prod_Label.Set_Markup
        ("<b>Producing:</b> " & Prod_Name (CR.Prod) & "   "
         & Img (CR.Shields) & "/" & Img (Cost) & " shields, "
         & Turns_Text (Turns_To_Complete (C))
         & (if CR.Celebrating then
              NL & "<span foreground='#c08000'><b>Celebrating"
              & " We Love the King Day!</b></span>"
            elsif Would_Celebrate (C, S) then
              NL & "<i>The people will celebrate next turn.</i>"
            else "")
         & (if Pollution_Chance (C) > 0 then
              NL & "<span foreground='#806000'>Pollution risk "
              & Img (Pollution_Chance (C)) & "% per turn"
              & (if Pollution_Chance (C) >= 10 then
                   " (Mass Transit / Recycling Center help)" else "")
              & "</span>"
            else ""));
      declare
         Q : Unbounded_String;
      begin
         for I in 1 .. CR.Queue_Len loop
            Append (Q, (if I > 1 then ", " else "") & Img (I) & ". "
                    & Prod_Name (CR.Queue (I)));
         end loop;
         Queue_Label.Set_Markup
           ("<b>Then:</b> " & (if CR.Queue_Len = 0
                               then "<i>(queue empty)</i>"
                               else To_String (Q)));
      end;
      if BC > 0 then
         Buy_Button.Set_Label ("Buy for " & Img (BC) & " gold");
      else
         Buy_Button.Set_Label ("Buy");
      end if;
      Buy_Button.Set_Sensitive
        (BC > 0 and then BC <= G.Players (CR.Owner).Gold
         and then not CR.Bought);

      for K in Building_Kind loop
         if CR.Buildings (K) then
            if Length (B) > 0 then
               Append (B, ", ");
            end if;
            Append (B, Img (Building_Table (K).Name));
         end if;
      end loop;
      if Length (B) = 0 then
         B := To_Unbounded_String ("none");
      end if;
      Bld_Label.Set_Markup ("<b>Buildings:</b> " & To_String (B));

      Cur := G.Map (CR.X, CR.Y).Units;
      while Cur /= No_Unit loop
         if Length (U) > 0 then
            Append (U, ", ");
         end if;
         Append (U, Unit_Name (Cur));
         Cur := G.Units (Cur).Next;
      end loop;
      if Length (U) = 0 then
         U := To_Unbounded_String ("none");
      end if;
      Units_Label.Set_Markup
        ("<b>Units present:</b> " & To_String (U) & NL
         & "<b>Units supported:</b> " & Img (S.Supported)
         & " (" & Img (S.Free_Units) & " free)");
      City_Map.Queue_Draw;
   end Refresh_City;

   function City_Map_Draw
     (Self : access Gtk_Widget_Record'Class; Cr : Cairo.Cairo_Context)
      return Boolean
   is
      pragma Unreferenced (Self);
      use Cairo;
      C  : constant City_Id := Cur_City;
      Cty : City_Rec renames G.Cities (C);
      Ts : constant Gdouble := Gdouble (City_Ts);
      Pi : constant := Ada.Numerics.Pi;
   begin
      Render.Set_RGB (Cr, 0.0, 0.0, 0.0);
      Paint (Cr);
      for I in 1 .. Num_Radius loop
         declare
            X  : constant Integer := City_Tile_X (C, I);
            Y  : constant Integer := City_Tile_Y (C, I);
            Px : constant Gdouble := Gdouble ((City_Offsets (I).DX + 2)
                                              * City_Ts);
            Py : constant Gdouble := Gdouble ((City_Offsets (I).DY + 2)
                                              * City_Ts);
         begin
            if On_Map (Y) and then Explored (Cty.Owner, X, Y) then
               Render.Draw_Terrain (Cr, Px, Py, Ts, X, Y);
               if I = 1 then
                  Render.Draw_City (Cr, Px, Py, Ts, C, False);
               elsif Cty.Worked (I) then
                  declare
                     Yl : constant Yield := Tile_Yield (X, Y, Cty.Owner, C);
                     Sz : constant Gdouble := 7.0;
                  begin
                     Set_Source_Rgba (Cr, 0.0, 0.0, 0.0, 0.35);
                     Rectangle (Cr, Px + 1.0, Py + Ts - 3.0 * Sz - 4.0,
                                Ts - 2.0, 3.0 * Sz + 3.0);
                     Cairo.Fill (Cr);
                     for F in 1 .. Integer'Min (Yl.Food, 6) loop
                        Render.Set_RGB (Cr, 0.2, 0.95, 0.2);
                        Arc (Cr, Px + 2.0 + Gdouble (F - 1) * Sz + Sz / 2.0,
                             Py + Ts - 3.0 * Sz - 3.0 + Sz / 2.0, Sz / 2.0 - 0.5,
                             0.0, 2.0 * Pi);
                        Cairo.Fill (Cr);
                     end loop;
                     for F in 1 .. Integer'Min (Yl.Shields, 6) loop
                        Render.Set_RGB (Cr, 0.85, 0.45, 0.1);
                        Rectangle (Cr, Px + 2.0 + Gdouble (F - 1) * Sz,
                                   Py + Ts - 2.0 * Sz - 2.0, Sz - 1.0, Sz - 1.0);
                        Cairo.Fill (Cr);
                     end loop;
                     for F in 1 .. Integer'Min (Yl.Trade, 6) loop
                        Render.Set_RGB (Cr, 1.0, 0.9, 0.2);
                        Move_To (Cr, Px + 2.0 + Gdouble (F - 1) * Sz + Sz / 2.0,
                                 Py + Ts - Sz - 1.0);
                        Rel_Line_To (Cr, Sz / 2.0, Sz / 2.0);
                        Rel_Line_To (Cr, -Sz / 2.0, Sz / 2.0);
                        Rel_Line_To (Cr, -Sz / 2.0, -Sz / 2.0);
                        Close_Path (Cr);
                        Cairo.Fill (Cr);
                     end loop;
                  end;
               else
                  if G.Map (X, Y).Worked_By /= No_City then
                     Set_Source_Rgba (Cr, 0.6, 0.0, 0.0, 0.35);
                     Rectangle (Cr, Px, Py, Ts, Ts);
                     Cairo.Fill (Cr);
                  end if;
                  Render.Draw_Fog (Cr, Px, Py, Ts);
               end if;
               if I > 1 and then G.Map (X, Y).Units /= No_Unit
                 and then Visible (Cty.Owner, X, Y)
                 and then G.Units (G.Map (X, Y).Units).Owner /= Cty.Owner
               then
                  Render.Draw_Unit (Cr, Px, Py, Ts, G.Map (X, Y).Units,
                                    False);
               end if;
            end if;
         end;
      end loop;
      return True;
   exception
      when E : others =>
         Report_Error (E, Popup => False);
         return True;
   end City_Map_Draw;

   function City_Map_Click
     (Self : access Gtk_Widget_Record'Class;
      Event : Gdk.Event.Gdk_Event_Button) return Boolean
   is
      pragma Unreferenced (Self);
      DX : constant Integer := Integer (Gdouble'Floor (Event.X)) / City_Ts - 2;
      DY : constant Integer := Integer (Gdouble'Floor (Event.Y)) / City_Ts - 2;
   begin
      if Cur_City = No_City then
         return True;
      end if;
      for I in 1 .. Num_Radius loop
         if City_Offsets (I).DX = DX and then City_Offsets (I).DY = DY then
            Toggle_Tile (Cur_City, I);
            Refresh_City;
            exit;
         end if;
      end loop;
      return True;
   exception
      when E : others =>
         Report_Error (E, Popup => True);
         return True;
   end City_Map_Click;

   procedure Prod_Changed
     (Self : access Gtk.Combo_Box.Gtk_Combo_Box_Record'Class)
   is
      pragma Unreferenced (Self);
      I : constant Integer := Integer (Prod_Combo.Get_Active) + 1;
   begin
      if Updating or else I < 1 or else I > Num_Choices then
         return;
      end if;
      Set_Production (Cur_City, Choices (I));
      Refresh_City;
   end Prod_Changed;

   procedure Focus_Changed
     (Self : access Gtk.Combo_Box.Gtk_Combo_Box_Record'Class)
   is
      pragma Unreferenced (Self);
      I : constant Integer := Integer (Focus_Combo.Get_Active);
   begin
      if Updating or else I < 0 then
         return;
      end if;
      G.Cities (Cur_City).Focus := Focus_Kind'Val (I);
      Assign_Workers (Cur_City);
      Refresh_City;
   end Focus_Changed;

   procedure Queue_Add_Clicked (Self : access Gtk_Button_Record'Class) is
      pragma Unreferenced (Self);
      I : constant Integer := Integer (Queue_Combo.Get_Active) + 1;
   begin
      if I >= 1 and then I <= Num_Choices then
         Queue_Add (Cur_City, Choices (I));
         Refresh_City;
      end if;
   end Queue_Add_Clicked;

   procedure Queue_Clear_Clicked (Self : access Gtk_Button_Record'Class) is
      pragma Unreferenced (Self);
   begin
      Queue_Clear (Cur_City);
      Refresh_City;
   end Queue_Clear_Clicked;

   procedure Buy_Clicked (Self : access Gtk_Button_Record'Class) is
      pragma Unreferenced (Self);
      C    : constant City_Id := Cur_City;
      Cost : constant Natural := Buy_Cost (C);
   begin
      if Ask ("Buy " & Prod_Name (G.Cities (C).Prod) & " for "
              & Img (Cost) & " gold?  (treasury: "
              & Img (G.Players (G.Cities (C).Owner).Gold) & ")")
      then
         if Buy (C) then
            Refresh_City;
         end if;
      end if;
   end Buy_Clicked;

   procedure City_Dialog (C : City_Id) is
      D     : Gtk_Dialog;
      Box   : Gtk_Box;
      Top   : Gtk_Hbox;
      Right : Gtk_Vbox;
      Row   : Gtk_Hbox;
      Frame : Gtk_Frame;
      R     : Gtk_Response_Type;
      CR    : City_Rec renames G.Cities (C);
      S     : City_Stats;
      Active : Integer := -1;
   begin
      if C = No_City or else not CR.Alive then
         return;
      end if;
      Cur_City := C;
      D := New_Dialog (City_Name (C));
      Box := D.Get_Content_Area;
      Gtk_New_Hbox (Top, False, 10);
      Box.Pack_Start (Top, False, False, 4);

      Gtk_New (City_Map);
      City_Map.Set_Size_Request (5 * City_Ts, 5 * City_Ts);
      City_Map.On_Draw (City_Map_Draw'Access);
      City_Map.Add_Events (Gdk.Event.Button_Press_Mask);
      City_Map.On_Button_Press_Event (City_Map_Click'Access);
      Gtk_New (Frame);
      Frame.Add (City_Map);
      Top.Pack_Start (Frame, False, False, 0);

      Gtk_New_Vbox (Right, False, 4);
      Top.Pack_Start (Right, True, True, 0);
      City_Info := Make_Label ("", Markup => True);
      City_Info.Set_Size_Request (380, -1);
      Right.Pack_Start (City_Info, False, False, 0);

      Gtk_New_Hbox (Row, False, 6);
      Right.Pack_Start (Row, False, False, 4);
      Row.Pack_Start (Make_Label ("Citizen focus:"), False, False, 0);
      Gtk_New (Focus_Combo);
      Focus_Combo.Append_Text ("Balanced");
      Focus_Combo.Append_Text ("Food");
      Focus_Combo.Append_Text ("Production");
      Focus_Combo.Append_Text ("Trade");
      Row.Pack_Start (Focus_Combo, False, False, 0);

      Prod_Label := Make_Label ("", Markup => True);
      Box.Pack_Start (Prod_Label, False, False, 4);

      Gtk_New_Hbox (Row, False, 6);
      Box.Pack_Start (Row, False, False, 2);
      Row.Pack_Start (Make_Label ("Change to:"), False, False, 0);
      Gtk_New (Prod_Combo);
      Row.Pack_Start (Prod_Combo, True, True, 0);
      Gtk_New (Buy_Button, "Buy");
      Row.Pack_Start (Buy_Button, False, False, 0);

      Gtk_New_Hbox (Row, False, 6);
      Box.Pack_Start (Row, False, False, 2);
      Row.Pack_Start (Make_Label ("Queue:"), False, False, 0);
      Gtk_New (Queue_Combo);
      Row.Pack_Start (Queue_Combo, True, True, 0);
      declare
         Add_B, Clear_B : Gtk_Button;
      begin
         Gtk_New (Add_B, "Add to queue");
         Add_B.On_Clicked (Queue_Add_Clicked'Access);
         Row.Pack_Start (Add_B, False, False, 0);
         Gtk_New (Clear_B, "Clear");
         Clear_B.On_Clicked (Queue_Clear_Clicked'Access);
         Row.Pack_Start (Clear_B, False, False, 0);
      end;
      Queue_Label := Make_Label ("", Markup => True);
      Queue_Label.Set_Size_Request (600, -1);
      Box.Pack_Start (Queue_Label, False, False, 2);

      Bld_Label := Make_Label ("", Markup => True);
      Bld_Label.Set_Size_Request (600, -1);
      Box.Pack_Start (Bld_Label, False, False, 4);
      Units_Label := Make_Label ("", Markup => True);
      Box.Pack_Start (Units_Label, False, False, 4);

      --  production choices
      Updating := True;
      Num_Choices := 0;
      S := Compute (C);
      for K in Unit_Kind loop
         if Can_Build_Unit (C, K) and then Num_Choices < Max_Choices then
            Num_Choices := Num_Choices + 1;
            Choices (Num_Choices) :=
              (Is_Unit => True, Unit => K, Building => Barracks);
         end if;
      end loop;
      for B in Building_Kind loop
         if Can_Build (C, B) and then Num_Choices < Max_Choices then
            Num_Choices := Num_Choices + 1;
            Choices (Num_Choices) :=
              (Is_Unit => False, Unit => Warriors, Building => B);
         end if;
      end loop;
      for I in 1 .. Num_Choices loop
         declare
            Pr   : constant Production := Choices (I);
            Cost : constant Positive := Prod_Cost (C, Pr);
            Remain : constant Integer := Integer'Max (0, Cost - CR.Shields);
            T    : constant Integer :=
              (if S.Shield_Surplus > 0
               then (Remain + S.Shield_Surplus - 1) / S.Shield_Surplus
               else -1);
            Extra : constant String :=
              (if Pr.Is_Unit then
                 "  [" & Img (Unit_Table (Pr.Unit).Attack) & "/"
                 & Img (Unit_Table (Pr.Unit).Defense) & "/"
                 & Img (Unit_Table (Pr.Unit).Moves) & "]"
               else
                 "  - " & Img (Building_Table (Pr.Building).Help)
                 & (if Pr.Building in Wonder_Kind then " (wonder)" else ""));
         begin
            Prod_Combo.Append_Text
              (Prod_Name (Pr) & " (" & Img (Cost) & ", "
               & Turns_Text (Integer'Max (T, (if T < 0 then -1 else 1)))
               & ")" & Extra);
            Queue_Combo.Append_Text (Prod_Name (Pr) & " (" & Img (Cost) & ")");
            if Pr = CR.Prod then
               Active := I - 1;
            end if;
         end;
      end loop;
      if Active >= 0 then
         Prod_Combo.Set_Active (Gint (Active));
      end if;
      Queue_Combo.Set_Active (0);
      Focus_Combo.Set_Active (Gint (Focus_Kind'Pos (CR.Focus)));
      Updating := False;
      Prod_Combo.On_Changed (Prod_Changed'Access);
      Focus_Combo.On_Changed (Focus_Changed'Access);
      Buy_Button.On_Clicked (Buy_Clicked'Access);

      declare
         W : Gtk_Widget;
         pragma Unreferenced (W);
      begin
         if G.Map (CR.X, CR.Y).Units /= No_Unit then
            W := D.Add_Button ("Activate units", Gtk_Response_Accept);
         end if;
      end;
      Add_Close (D);
      Refresh_City;
      D.Show_All;
      R := D.Run;
      D.Destroy;
      if R = Gtk_Response_Accept then
         Activated_City := C;
      end if;
      CR.Needs_Choice := False;
      Cur_City := No_City;
      Changed;
   end City_Dialog;

   ------------------------------------------------------------------
   --  Research
   ------------------------------------------------------------------
   Tech_Combo  : Gtk_Combo_Box_Text;
   Tech_Label  : Gtk_Label;
   Tech_List   : array (1 .. 64) of Tech_Kind;
   Num_Techs   : Natural := 0;

   function Enables (T : Tech_Kind) return String is
      S : Unbounded_String;
      procedure Add (X : String) is
      begin
         if Length (S) > 0 then
            Append (S, ", ");
         end if;
         Append (S, X);
      end Add;
   begin
      for K in Unit_Kind loop
         if Unit_Table (K).Tech = T then
            Add (Img (Unit_Table (K).Name) & " (unit)");
         end if;
      end loop;
      for B in Building_Kind loop
         if Building_Table (B).Tech = T then
            Add (Img (Building_Table (B).Name)
                 & (if B in Wonder_Kind then " (wonder)" else ""));
         end if;
      end loop;
      for Gv in Government_Kind loop
         if Gov_Table (Gv).Tech = T and then Gv /= Anarchy
           and then Gv /= Despotism
         then
            Add (Img (Gov_Table (Gv).Name) & " (government)");
         end if;
      end loop;
      if T = Bridge_Building then
         Add ("roads on rivers");
      end if;
      for O in Real_Tech loop
         if Tech_Table (O).Req1 = T or else Tech_Table (O).Req2 = T then
            Add ("leads to " & Img (Tech_Table (O).Name));
         end if;
      end loop;
      if Length (S) = 0 then
         return "nothing special";
      end if;
      return To_String (S);
   end Enables;

   procedure Tech_Changed
     (Self : access Gtk.Combo_Box.Gtk_Combo_Box_Record'Class)
   is
      pragma Unreferenced (Self);
      I : constant Integer := Integer (Tech_Combo.Get_Active) + 1;
   begin
      if I >= 1 and then I <= Num_Techs then
         Tech_Label.Set_Text ("Allows: " & Enables (Tech_List (I)));
      end if;
   end Tech_Changed;

   procedure Research_Dialog is
      P   : constant Player_Index := Human;
      PR  : Player_Rec renames G.Players (P);
      D   : Gtk_Dialog;
      Box : Gtk_Box;
      W   : Gtk_Widget;
      R   : Gtk_Response_Type;
      Inc : constant Integer := Research_Income (P);
      Cost : constant Positive := Tech_Cost (P);
      Active : Integer := 0;
      pragma Unreferenced (W);
   begin
      Num_Techs := 0;
      for T in Real_Tech loop
         if Can_Research (P, T) then
            Num_Techs := Num_Techs + 1;
            Tech_List (Num_Techs) := T;
            if T = PR.Researching then
               Active := Num_Techs - 1;
            end if;
         end if;
      end loop;
      if Num_Techs = 0 then
         Info ("There is nothing left to research. Science now produces "
               & "Future Technologies.");
         return;
      end if;
      D := New_Dialog ("Science Advisor");
      Box := D.Get_Content_Area;
      Box.Pack_Start (Make_Label
        ("<b>Choose the next technology to research.</b>" & NL
         & "Progress: " & Img (PR.Bulbs) & "/" & Img (Cost)
         & " bulbs, +" & Img (Inc) & " per turn"
         & (if Inc > 0 then " (about "
              & Img (Integer'Max (1, (Cost - PR.Bulbs + Inc - 1) / Inc))
              & " turns)" else "") & NL
         & "Known technologies: " & Img (Known_Count (P)),
         Markup => True), False, False, 4);
      Gtk_New (Tech_Combo);
      for I in 1 .. Num_Techs loop
         Tech_Combo.Append_Text (Img (Tech_Table (Tech_List (I)).Name));
      end loop;
      Box.Pack_Start (Tech_Combo, False, False, 4);
      Tech_Label := Make_Label ("");
      Tech_Label.Set_Size_Request (420, -1);
      Box.Pack_Start (Tech_Label, False, False, 4);
      Tech_Combo.On_Changed (Tech_Changed'Access);
      Tech_Combo.Set_Active (Gint (Active));
      W := D.Add_Button ("Research", Gtk_Response_OK);
      D.Show_All;
      R := D.Run;
      if R = Gtk_Response_OK or else PR.Researching = No_Tech then
         declare
            I : constant Integer := Integer (Tech_Combo.Get_Active) + 1;
         begin
            if I >= 1 and then I <= Num_Techs then
               PR.Researching := Tech_List (I);
            end if;
         end;
      end if;
      D.Destroy;
      Changed;
   end Research_Dialog;

   ------------------------------------------------------------------
   --  Taxes
   ------------------------------------------------------------------
   procedure Tax_Dialog is
      P   : constant Player_Index := Human;
      PR  : Player_Rec renames G.Players (P);
      Max : constant Natural := Gov_Table (PR.Gov).Max_Rate;
      D   : Gtk_Dialog;
      Box : Gtk_Box;
      Tax, Lux : Gtk_Spin_Button;
      W   : Gtk_Widget;
      R   : Gtk_Response_Type;
      pragma Unreferenced (W);
   begin
      if PR.Gov = Anarchy then
         Info ("During Anarchy there are no taxes and no science.");
         return;
      end if;
      D := New_Dialog ("Tax Rates");
      Box := D.Get_Content_Area;
      Box.Pack_Start (Make_Label
        ("Trade is split between taxes (gold), luxuries (happiness) and"
         & " science. The rest goes to science." & NL
         & "Maximum rate under " & Img (Gov_Table (PR.Gov).Name) & ": "
         & Img (Max * 10) & "%" & NL
         & "Current: tax " & Img (PR.Tax * 10) & "%, lux "
         & Img (PR.Lux * 10) & "%, science "
         & Img ((10 - PR.Tax - PR.Lux) * 10) & "%" & NL
         & "Income: " & Img (Gold_Income (P)) & " gold, "
         & Img (Research_Income (P)) & " bulbs per turn."),
         False, False, 4);
      Box.Pack_Start (Make_Label ("Tax (x10%):"), False, False, 2);
      Gtk_New (Tax, 0.0, Gdouble (Max), 1.0);
      Tax.Set_Value (Gdouble (PR.Tax));
      Box.Pack_Start (Tax, False, False, 2);
      Box.Pack_Start (Make_Label ("Luxury (x10%):"), False, False, 2);
      Gtk_New (Lux, 0.0, Gdouble (Max), 1.0);
      Lux.Set_Value (Gdouble (PR.Lux));
      Box.Pack_Start (Lux, False, False, 2);
      W := D.Add_Button ("Cancel", Gtk_Response_Cancel);
      W := D.Add_Button ("Apply", Gtk_Response_OK);
      D.Show_All;
      R := D.Run;
      if R = Gtk_Response_OK then
         PR.Tax := Natural (Tax.Get_Value_As_Int);
         PR.Lux := Natural (Lux.Get_Value_As_Int);
         if PR.Tax + PR.Lux > 10 then
            PR.Lux := 10 - PR.Tax;
         end if;
         Clamp_Rates (P);
         for C in City_Index loop
            if G.Cities (C).Alive and then G.Cities (C).Owner = P
              and then not G.Cities (C).Manual
            then
               Assign_Workers (C);
            end if;
         end loop;
      end if;
      D.Destroy;
      Changed;
   end Tax_Dialog;

   ------------------------------------------------------------------
   --  Government
   ------------------------------------------------------------------
   function Gov_Help (Gv : Government_Kind) return String is
   begin
      case Gv is
         when Anarchy =>
            return "No taxes or science.";
         when Despotism =>
            return "-1 on tiles producing more than 2. 3 free units/city."
              & " Martial law.";
         when Monarchy =>
            return "No tile penalty, max rate 70%, 3 free units/city,"
              & " martial law.";
         when Republic =>
            return "+1 trade on tiles with trade, max rate 80%. Every unit "
              & "costs a shield; units far from home cause unhappiness.";
         when Democracy =>
            return "+1 trade, very low corruption, max rate 90%. Units "
              & "abroad cause 2 unhappy each.";
      end case;
   end Gov_Help;

   procedure Revolution_Dialog is
      P   : constant Player_Index := Human;
      PR  : Player_Rec renames G.Players (P);
      D   : Gtk_Dialog;
      Box : Gtk_Box;
      Cmb : Gtk_Combo_Box_Text;
      Opts : array (1 .. 5) of Government_Kind := (others => Despotism);
      N   : Natural := 0;
      W   : Gtk_Widget;
      R   : Gtk_Response_Type;
      Txt : Unbounded_String;
      pragma Unreferenced (W);
   begin
      for Gv in Government_Kind loop
         if Can_Use_Gov (P, Gv) and then Gv /= PR.Gov then
            N := N + 1;
            Opts (N) := Gv;
         end if;
         if Gv /= Anarchy then
            Append (Txt, Img (Gov_Table (Gv).Name) & ": " & Gov_Help (Gv)
                    & (if Can_Use_Gov (P, Gv) then "" else
                         "  (needs " & Img (Tech_Table (Gov_Table (Gv).Tech)
                                            .Name) & ")") & NL);
         end if;
      end loop;
      if PR.Gov = Anarchy then
         Info ("Your people are in Anarchy. A new government ("
               & Img (Gov_Table (PR.Target_Gov).Name) & ") will be formed in "
               & Img (PR.Anarchy_Turns) & " turn(s).");
         return;
      end if;
      if N = 0 then
         Info ("You know no other form of government yet." & NL & NL
               & To_String (Txt));
         return;
      end if;
      D := New_Dialog ("Revolution");
      Box := D.Get_Content_Area;
      Box.Pack_Start (Make_Label
        ("Current government: " & Img (Gov_Table (PR.Gov).Name) & NL & NL
         & To_String (Txt) & NL
         & "A revolution causes 2 turns of Anarchy."), False, False, 4);
      Gtk_New (Cmb);
      for I in 1 .. N loop
         Cmb.Append_Text (Img (Gov_Table (Opts (I)).Name));
      end loop;
      Cmb.Set_Active (Gint (N - 1));
      Box.Pack_Start (Cmb, False, False, 4);
      W := D.Add_Button ("Cancel", Gtk_Response_Cancel);
      W := D.Add_Button ("Revolution!", Gtk_Response_OK);
      D.Show_All;
      R := D.Run;
      if R = Gtk_Response_OK and then Cmb.Get_Active >= 0 then
         Start_Revolution (P, Opts (Integer (Cmb.Get_Active) + 1));
      end if;
      D.Destroy;
      Changed;
   end Revolution_Dialog;

   ------------------------------------------------------------------
   --  Diplomacy
   ------------------------------------------------------------------
   Dip_Buttons : array (Player_Index) of Gtk_Button := (others => null);
   Dip_Dialog  : Gtk_Dialog;
   Dip_Choice  : Player_Id := No_Player;

   procedure Dip_Clicked (Self : access Gtk_Button_Record'Class) is
   begin
      for P in Player_Index loop
         if Dip_Buttons (P) /= null and then Gtk_Button (Self) = Dip_Buttons (P)
         then
            Dip_Choice := P;
         end if;
      end loop;
      Dip_Dialog.Response (Gtk_Response_OK);
   end Dip_Clicked;


   function Rel_Text (R : Relation_Kind) return String is
   begin
      case R is
         when War        => return "<span foreground='red'>AT WAR</span>";
         when Ceasefire  => return "<span foreground='orange'>ceasefire</span>";
         when Peace      => return "at peace";
         when No_Contact => return "no contact";
      end case;
   end Rel_Text;

   --  Pick one item from a list; returns 0 if cancelled.
   type Label_List is array (Positive range <>) of Unbounded_String;

   function Pick (Title, Text : String; Items : Label_List) return Natural is
      D   : constant Gtk_Dialog := New_Dialog (Title);
      Cmb : Gtk_Combo_Box_Text;
      W   : Gtk_Widget;
      R   : Gtk_Response_Type;
      Res : Natural := 0;
      pragma Unreferenced (W);
   begin
      D.Get_Content_Area.Pack_Start (Make_Label (Text), False, False, 4);
      Gtk_New (Cmb);
      for I in Items'Range loop
         Cmb.Append_Text (To_String (Items (I)));
      end loop;
      Cmb.Set_Active (0);
      D.Get_Content_Area.Pack_Start (Cmb, False, False, 4);
      W := D.Add_Button ("Cancel", Gtk_Response_Cancel);
      W := D.Add_Button ("OK", Gtk_Response_OK);
      D.Show_All;
      R := D.Run;
      if R = Gtk_Response_OK and then Cmb.Get_Active >= 0 then
         Res := Natural (Cmb.Get_Active) + 1;
      end if;
      D.Destroy;
      return Res;
   end Pick;

   function Techs_For (From, To : Player_Index; Giver_Must_Know : Boolean)
     return Label_List
   is
      L : Label_List (1 .. 64);
      N : Natural := 0;
   begin
      for T in Real_Tech loop
         if (not Giver_Must_Know or else Has_Tech (From, T))
           and then Has_Tech (From, T) and then Can_Research (To, T)
         then
            N := N + 1;
            L (N) := To_Unbounded_String (Img (Tech_Table (T).Name));
         end if;
      end loop;
      return L (1 .. N);
   end Techs_For;

   function Tech_Named (S : Unbounded_String) return Tech_Kind is
   begin
      for T in Real_Tech loop
         if Img (Tech_Table (T).Name) = To_String (S) then
            return T;
         end if;
      end loop;
      return No_Tech;
   end Tech_Named;

   procedure Talk (Q : Player_Index) is
      Rel : constant Relation_Kind := G.Players (Human).Relations (Q);
      D   : constant Gtk_Dialog := New_Dialog ("Talks with the " & Civ_Name (Q));
      W   : Gtk_Widget;
      R   : Gtk_Response_Type;
      pragma Unreferenced (W);
      Resp_War    : constant Gtk_Response_Type := 1;
      Resp_Cease  : constant Gtk_Response_Type := 2;
      Resp_Peace  : constant Gtk_Response_Type := 3;
      Resp_Trade  : constant Gtk_Response_Type := 4;
      Resp_Gift   : constant Gtk_Response_Type := 5;
      Resp_Demand : constant Gtk_Response_Type := 6;
      Busy : constant Boolean := Talked_Turn (Q) = G.Turn;
   begin
      D.Get_Content_Area.Pack_Start (Make_Label
        ("<big><b>" & Civ_Name (Q) & "</b></big>  ("
         & Img (Gov_Table (G.Players (Q).Gov).Name) & ")" & NL
         & "Relations: " & Rel_Text (Rel)
         & (if Rel = Ceasefire then " ("
              & Img (16 - Natural'Min (16, G.Players (Q).Relation_Age (Human)))
              & " turns left)" else "") & NL
         & "Their attitude towards you: <b>" & AI.Attitude_Word (Q, Human)
         & "</b>" & NL
         & "Cities " & Img (City_Count (Q)) & ", military " & Img (Strength (Q))
         & " (yours " & Img (Strength (Human)) & ")" & NL
         & (if G.Players (Human).Embassy (Q) then
              "Embassy: techs " & Img (Known_Count (Q)) & " (yours "
              & Img (Known_Count (Human)) & "), gold "
              & Img (G.Players (Q).Gold) & ", researching "
              & (if G.Players (Q).Researching = No_Tech then "nothing"
                 else Img (Tech_Table (G.Players (Q).Researching).Name))
            else "<i>No embassy: send a Diplomat into one of their cities "
              & "to learn their treasury and research.</i>") & NL
         & (if Busy then NL & "<i>They have nothing more to discuss this "
              & "turn.</i>" else ""), Markup => True), False, False, 6);
      if not Busy then
         if Rel in Peace | Ceasefire then
            W := D.Add_Button ("Declare war", Resp_War);
            W := D.Add_Button ("Exchange technology", Resp_Trade);
            W := D.Add_Button ("Demand tribute", Resp_Demand);
         end if;
         if Rel = War then
            W := D.Add_Button ("Propose ceasefire", Resp_Cease);
         end if;
         if Rel in War | Ceasefire then
            W := D.Add_Button ("Propose peace", Resp_Peace);
         end if;
         if Rel /= War then
            W := D.Add_Button ("Give a gift", Resp_Gift);
         end if;
      end if;
      Add_Close (D);
      D.Show_All;
      R := D.Run;
      D.Destroy;

      if R in Resp_Cease | Resp_Peace | Resp_Trade | Resp_Demand then
         Talked_Turn (Q) := G.Turn;
      end if;

      if R = Resp_War then
         if Ask ("Really declare war on the " & Civ_Name (Q) & "?"
                 & (if Rel in Peace | Ceasefire then
                      " Breaking a treaty will anger every civilization."
                    else ""))
         then
            Declare_War (Human, Q);
         end if;
      elsif R = Resp_Cease then
         if AI.Accepts_Ceasefire (Q, Human) then
            Make_Ceasefire (Human, Q);
            Info ("The " & Civ_Name (Q) & " agree to a ceasefire for 16 turns."
                  & " Use the time to make a lasting peace.");
         else
            Info ("The " & Civ_Name (Q) & " refuse. They will fight on.");
         end if;
      elsif R = Resp_Peace then
         if AI.Accepts_Peace (Q, Human) then
            Make_Peace (Human, Q);
            Info ("The " & Civ_Name (Q) & " accept your offer of peace.");
         else
            Info ("The " & Civ_Name (Q) & " laugh at your proposal.");
         end if;
      elsif R = Resp_Trade then
         declare
            Give : constant Label_List := Techs_For (Human, Q, True);
            Get  : constant Label_List := Techs_For (Q, Human, True);
            GI, TI : Natural;
         begin
            if Give'Length = 0 or else Get'Length = 0 then
               Info ((if Get'Length = 0 then "They know nothing you could "
                      & "learn right now." else "You know nothing they could "
                      & "learn right now."));
               return;
            end if;
            TI := Pick ("Exchange technology", "What do you want to learn?",
                        Get);
            if TI = 0 then
               return;
            end if;
            GI := Pick ("Exchange technology", "What will you teach them in "
                        & "return for " & To_String (Get (TI)) & "?", Give);
            if GI = 0 then
               return;
            end if;
            if AI.Accepts_Trade (Q, Human, Give => Tech_Named (Get (TI)),
                                 Get => Tech_Named (Give (GI)))
            then
               AI.Transfer_Tech (Q, Human, Tech_Named (Get (TI)));
               AI.Transfer_Tech (Human, Q, Tech_Named (Give (GI)));
               Change_Attitude (Q, Human, 4);
               Info ("Agreed! You learn " & To_String (Get (TI)) & ".");
            else
               Info ("The " & Civ_Name (Q) & " decline: they do not think "
                     & To_String (Give (GI)) & " is worth "
                     & To_String (Get (TI)) & " (attitude: "
                     & AI.Attitude_Word (Q, Human) & ").");
            end if;
         end;
      elsif R = Resp_Gift then
         declare
            Techs : constant Label_List := Techs_For (Human, Q, True);
            Items : Label_List (1 .. 3 + Techs'Length);
            N     : Natural := 0;
            Gold  : constant Integer := G.Players (Human).Gold;
            Choice : Natural;
            Amounts : constant array (1 .. 3) of Natural := (25, 50, 100);
            Amount_Of : array (1 .. 3) of Natural := (others => 0);
         begin
            for I in Amounts'Range loop
               if Amounts (I) <= Gold then
                  N := N + 1;
                  Items (N) := To_Unbounded_String
                    (Img (Amounts (I)) & " gold");
                  Amount_Of (N) := Amounts (I);
               end if;
            end loop;
            for T of Techs loop
               N := N + 1;
               Items (N) := T;
            end loop;
            if N = 0 then
               Info ("You have nothing to give.");
               return;
            end if;
            Choice := Pick ("Gift", "What will you give the "
                            & Civ_Name (Q) & "?", Items (1 .. N));
            if Choice = 0 then
               return;
            end if;
            if Choice <= 3 and then Amount_Of (Choice) > 0 then
               AI.Receive_Gift (Q, Human, Amount_Of (Choice), No_Tech);
            else
               AI.Receive_Gift (Q, Human, 0, Tech_Named (Items (Choice)));
            end if;
            Info ("The " & Civ_Name (Q) & " accept your gift. They are now "
                  & AI.Attitude_Word (Q, Human) & ".");
         end;
      elsif R = Resp_Demand then
         declare
            Techs : constant Label_List := Techs_For (Q, Human, True);
            Items : Label_List (1 .. 3 + Techs'Length);
            Choice : Natural;
         begin
            Items (1) := To_Unbounded_String ("50 gold");
            Items (2) := To_Unbounded_String ("100 gold");
            Items (3) := To_Unbounded_String ("200 gold");
            for I in Techs'Range loop
               Items (3 + I - Techs'First + 1) := Techs (I);
            end loop;
            Choice := Pick ("Demand tribute", "What do you demand from the "
                            & Civ_Name (Q) & "? (They pay only if they fear"
                            & " you; refusing makes them angry.)", Items);
            if Choice = 0 then
               return;
            end if;
            if AI.Pays_Tribute
              (Q, Human,
               (case Choice is when 1 => 50, when 2 => 100, when 3 => 200,
                               when others => 0),
               (if Choice > 3 then Tech_Named (Items (Choice)) else No_Tech))
            then
               Info ("The " & Civ_Name (Q) & " grudgingly pay the tribute.");
            else
               Info ("The " & Civ_Name (Q) & " refuse your demand. They are "
                     & "now " & AI.Attitude_Word (Q, Human) & ".");
            end if;
         end;
      end if;
   end Talk;

   procedure Diplomacy_Dialog is
      Box : Gtk_Box;
      Row : Gtk_Hbox;
      R   : Gtk_Response_Type;
      Any : Boolean := False;
      pragma Unreferenced (R);
   begin
      Dip_Dialog := New_Dialog ("Diplomacy");
      Box := Dip_Dialog.Get_Content_Area;
      Box.Pack_Start (Make_Label ("<b>Foreign Affairs</b>", Markup => True),
                      False, False, 4);
      Dip_Buttons := (others => null);
      Dip_Choice := No_Player;
      for Q in 2 .. G.Num_Players loop
         if Is_Alive (Q)
           and then G.Players (Human).Relations (Q) /= No_Contact
         then
            Any := True;
            Gtk_New_Hbox (Row, False, 8);
            Box.Pack_Start (Row, False, False, 2);
            declare
               Rel : constant Relation_Kind := G.Players (Human).Relations (Q);
               L   : constant Gtk_Label := Make_Label
                 ("<b>" & Civ_Name (Q) & "</b> ("
                  & Img (Gov_Table (G.Players (Q).Gov).Name) & ")  "
                  & Rel_Text (Rel)
                  & "  - " & AI.Attitude (Q) & ", "
                  & Img (City_Count (Q)) & " cities, military "
                  & Img (Strength (Q)) & " (yours "
                  & Img (Strength (Human)) & ")", Markup => True);
            begin
               L.Set_Size_Request (460, -1);
               Row.Pack_Start (L, True, True, 0);
               Gtk_New (Dip_Buttons (Q), "Talk...");
               Dip_Buttons (Q).On_Clicked (Dip_Clicked'Access);
               Row.Pack_Start (Dip_Buttons (Q), False, False, 0);
            end;
         end if;
      end loop;
      if not Any then
         Box.Pack_Start (Make_Label
           ("You have not met any other civilization yet."),
           False, False, 4);
      end if;
      Add_Close (Dip_Dialog);
      Dip_Dialog.Show_All;
      R := Dip_Dialog.Run;
      Dip_Dialog.Destroy;
      Dip_Buttons := (others => null);
      if Dip_Choice /= No_Player then
         Talk (Dip_Choice);
      end if;
      Changed;
   end Diplomacy_Dialog;

   ------------------------------------------------------------------
   --  Reports
   ------------------------------------------------------------------
   Rep_Buttons : array (City_Index) of Gtk_Button := (others => null);
   Rep_Dialog  : Gtk_Dialog;
   Rep_Choice  : City_Id := No_City;

   procedure Rep_Clicked (Self : access Gtk_Button_Record'Class) is
   begin
      for C in City_Index loop
         if Rep_Buttons (C) /= null and then Gtk_Button (Self) = Rep_Buttons (C)
         then
            Rep_Choice := C;
         end if;
      end loop;
      Rep_Dialog.Response (Gtk_Response_OK);
   end Rep_Clicked;

   procedure Cities_Report is
      Box : Gtk_Box;
      Inner : Gtk_Vbox;
      SW  : Gtk_Scrolled_Window;
      R   : Gtk_Response_Type;
   begin
      loop
         Rep_Dialog := New_Dialog ("Cities");
         Rep_Dialog.Set_Default_Size (640, 480);
         Box := Rep_Dialog.Get_Content_Area;
         Gtk_New (SW);
         SW.Set_Policy (Policy_Never, Policy_Automatic);
         Box.Pack_Start (SW, True, True, 0);
         Gtk_New_Vbox (Inner, False, 2);
         SW.Add (Inner);
         Rep_Buttons := (others => null);
         Rep_Choice := No_City;
         for C in City_Index loop
            if G.Cities (C).Alive and then G.Cities (C).Owner = Human then
               declare
                  S : constant City_Stats := Compute (C);
                  CR : City_Rec renames G.Cities (C);
               begin
                  Gtk_New (Rep_Buttons (C),
                           City_Name (C) & " (" & Img (CR.Size) & ")   food "
                           & Img (S.Food_Surplus) & ", shields "
                           & Img (S.Shield_Surplus) & ", trade "
                           & Img (S.Trade) & "   -> " & Prod_Name (CR.Prod)
                           & " " & Img (CR.Shields) & "/"
                           & Img (Prod_Cost (C, CR.Prod))
                           & (if S.Disorder then "   DISORDER" else ""));
                  Rep_Buttons (C).Set_Relief (Relief_None);
                  Rep_Buttons (C).On_Clicked (Rep_Clicked'Access);
                  Inner.Pack_Start (Rep_Buttons (C), False, False, 0);
               end;
            end if;
         end loop;
         Add_Close (Rep_Dialog);
         Rep_Dialog.Show_All;
         R := Rep_Dialog.Run;
         Rep_Dialog.Destroy;
         Rep_Buttons := (others => null);
         exit when R /= Gtk_Response_OK or else Rep_Choice = No_City;
         City_Dialog (Rep_Choice);
      end loop;
   end Cities_Report;

   procedure Civ_Report is
      Txt : Unbounded_String;
      D   : Gtk_Dialog;
      R   : Gtk_Response_Type;
      pragma Unreferenced (R);
   begin
      Append (Txt, "<b>The known world in " & Year_String (G.Turn)
              & "</b>" & NL & NL);
      for P in 1 .. G.Num_Players loop
         if P = Human or else G.Players (Human).Relations (P) /= No_Contact
         then
            Append (Txt, "<b>" & Civ_Name (P) & "</b>"
                    & (if P = Human then " (you)" else "")
                    & (if not G.Players (P).Alive then "  - destroyed" else "")
                    & NL);
            if G.Players (P).Alive then
               Append (Txt, "   " & Img (Gov_Table (G.Players (P).Gov).Name)
                       & ", " & Img (City_Count (P)) & " cities, "
                       & Img (Total_Citizens (P)) & " citizens, "
                       & Img (Known_Count (P)) & " techs, score "
                       & Img (Score (P)) & NL);
            end if;
         else
            Append (Txt, "<i>an unknown civilization</i>" & NL);
         end if;
      end loop;
      Append (Txt, NL & "<b>Wonders of the world</b>" & NL);
      for W in Wonder_Kind loop
         Append (Txt, "   " & Img (Building_Table (W).Name) & ": ");
         if G.Wonders (W) = No_City then
            Append (Txt, "not built");
         elsif G.Cities (G.Wonders (W)).Alive
           and then G.Cities (G.Wonders (W)).Buildings (W)
         then
            Append (Txt, City_Name (G.Wonders (W)) & " ("
                    & Civ_Name (G.Cities (G.Wonders (W)).Owner) & ")");
         else
            Append (Txt, "destroyed");
         end if;
         Append (Txt, NL);
      end loop;
      D := New_Dialog ("Civilizations");
      declare
         L : constant Gtk_Label := Make_Label (To_String (Txt), Markup => True);
      begin
         L.Set_Size_Request (480, -1);
         D.Get_Content_Area.Pack_Start (L, False, False, 4);
      end;
      Add_Close (D);
      D.Show_All;
      R := D.Run;
      D.Destroy;
   end Civ_Report;

   procedure Advisors_Dialog is
      use Advisors;
      Council : constant Advice_Vectors.Vector := Advisors.Council (Human);
      Txt : Unbounded_String;
      D   : Gtk_Dialog;
      SW  : Gtk_Scrolled_Window;
      R   : Gtk_Response_Type;
      pragma Unreferenced (R);
   begin
      Append (Txt, "<b>Your council reports, " & Year_String (G.Turn)
              & "</b>" & NL);
      for T in Topic loop
         declare
            Any : Boolean := False;
         begin
            for A of Council loop
               if A.About = T then
                  if not Any then
                     Append (Txt, NL & "<b>" & Title (T) & "</b>" & NL);
                     Any := True;
                  end if;
                  Append (Txt, (if A.Urgent then
                                  "  <span foreground='#c01010'><b>!</b> "
                                  & To_String (A.Text) & "</span>"
                                else "  - " & To_String (A.Text)) & NL);
               end if;
            end loop;
            if not Any and then T /= Environment then
               Append (Txt, NL & "<b>" & Title (T) & "</b>" & NL
                       & "  - Nothing to report." & NL);
            end if;
         end;
      end loop;
      D := New_Dialog ("Advisors");
      Gtk_New (SW);
      SW.Set_Policy (Policy_Never, Policy_Automatic);
      SW.Set_Size_Request (600, 460);
      declare
         L : constant Gtk_Label := Make_Label (To_String (Txt), Markup => True);
      begin
         L.Set_Line_Wrap (True);
         L.Set_Size_Request (570, -1);
         SW.Add (L);
      end;
      D.Get_Content_Area.Pack_Start (SW, True, True, 4);
      Add_Close (D);
      D.Show_All;
      R := D.Run;
      D.Destroy;
   end Advisors_Dialog;

   procedure Help_Dialog is
      D : Gtk_Dialog;
      R : Gtk_Response_Type;
      pragma Unreferenced (R);
   begin
      D := New_Dialog ("Help");
      D.Get_Content_Area.Pack_Start (Make_Label
        ("<b>Moving units</b>" & NL
         & "  Arrow keys / numeric keypad (1-9) / Home End PgUp PgDn" & NL
         & "  Right-click a tile: go there.  G then click: go to." & NL
         & "  Moving into an enemy attacks it." & NL & NL
         & "<b>Unit orders</b>" & NL
         & "  B  build city          F  fortify / sentry" & NL
         & "  R  build road          I  irrigate (or clear forest/jungle/swamp)"
         & NL
         & "  M  build mine          A  automate settlers" & NL
         & "  X  explore             S  sentry" & NL
         & "  Space  skip this turn  W  wait (next unit)" & NL
         & "  U  wake units on ship  L  load onto ship in city" & NL
         & "  Shift+U  upgrade an obsolete unit (in a city, costs gold)" & NL
         & "  R on a road builds a railroad once you know Railroad" & NL
         & "  Shift+D  disband       C  centre map on unit" & NL
         & "  E  caravan in a city: trade route / help wonder" & NL
         & "  P  clean up pollution (Settlers)" & NL
         & "  L  land an aircraft on a carrier on the same tile" & NL
         & "  Move a Diplomat or Spy into a foreign city for missions:" & NL
         & "     embassy, investigate, steal tech, sabotage, incite revolt"
         & NL & NL
         & "<b>Other</b>" & NL
         & "  Enter  end turn        N  next unit" & NL
         & "  + / -  zoom            T  tax rates" & NL
         & "  V  advisors (what needs attention)" & NL
         & "  Click own city: city screen.  Click a stack: cycle units." & NL
         & "  Middle-click: centre map.  Click the mini-map to scroll." & NL
         & NL & "<b>Tips</b>" & NL
         & "  Despotism penalises tiles making more than 2 of anything;" & NL
         & "  research Monarchy early.  Keep a defender in every city." & NL
         & "  Hills and rivers make great city sites.  Fortified units "
         & "on hills" & NL
         & "  are very hard to dislodge.  Walls triple defence." & NL
         & "  Caravans sent 9+ tiles away open trade routes that pay every"
         & " turn." & NL
         & "  In the city screen, click tiles to choose where citizens work."
         & NL
         & "  Win by conquest, or be first to build the Space Colony"
         & " (Space Flight)." & NL
         & "  Barbarians raid from the sea and the wilds: keep defenders"
         & " home!" & NL & NL
         & "<b>The modern age</b>" & NL
         & "  Aircraft fly over anything but must end in a city or on a"
         & " carrier:" & NL
         & "  Fighters the same turn, Bombers by the next.  Only Fighters"
         & " can" & NL
         & "  attack aircraft in flight.  Fighters intercept air attacks."
         & NL
         & "  Big productive cities pollute; polluted tiles yield half."
         & "  Too much" & NL
         & "  pollution in the world fills the warming meter and changes"
         & " the climate." & NL
         & "  Once anyone builds the Manhattan Project, Nuclear missiles"
         & " can be built." & NL
         & "  An SDI Defense shoots down nukes aimed within 3 tiles.",
         Markup => True), False, False, 4);
      Add_Close (D);
      D.Show_All;
      R := D.Run;
      D.Destroy;
   end Help_Dialog;

   ------------------------------------------------------------------
   --  Technology tree
   ------------------------------------------------------------------
   Box_W : constant := 150;
   Box_H : constant := 30;
   Gap_X : constant := 46;
   Gap_Y : constant := 10;
   type Tech_Pos is record
      Col, Row : Natural := 0;
   end record;
   Tech_Layout : array (Real_Tech) of Tech_Pos;
   Tree_Cols, Tree_Rows : Natural := 0;
   Tree_Area  : Gtk_Drawing_Area;
   Tree_Info  : Gtk_Label;
   Tree_Hover : Tech_Kind := No_Tech;

   function Depth (T : Tech_Kind) return Natural is
   begin
      if T = No_Tech then
         return 0;
      end if;
      declare
         R1 : constant Tech_Kind := Tech_Table (T).Req1;
         R2 : constant Tech_Kind := Tech_Table (T).Req2;
         D  : Natural := 0;
      begin
         if R1 /= No_Tech then
            D := Natural'Max (D, 1 + Depth (R1));
         end if;
         if R2 /= No_Tech then
            D := Natural'Max (D, 1 + Depth (R2));
         end if;
         return D;
      end;
   end Depth;

   procedure Layout_Tree is
      Rows : array (0 .. 30) of Natural := (others => 0);
   begin
      Tree_Cols := 0;
      Tree_Rows := 0;
      for T in Real_Tech loop
         declare
            D : constant Natural := Depth (T);
         begin
            Tech_Layout (T) := (Col => D, Row => Rows (D));
            Rows (D) := Rows (D) + 1;
            Tree_Cols := Natural'Max (Tree_Cols, D + 1);
            Tree_Rows := Natural'Max (Tree_Rows, Rows (D));
         end;
      end loop;
   end Layout_Tree;

   function Box_X (T : Tech_Kind) return Gdouble is
     (Gdouble (10 + Tech_Layout (T).Col * (Box_W + Gap_X)));
   function Box_Y (T : Tech_Kind) return Gdouble is
     (Gdouble (10 + Tech_Layout (T).Row * (Box_H + Gap_Y)));

   function Tech_At (X, Y : Gdouble) return Tech_Kind is
   begin
      for T in Real_Tech loop
         if X >= Box_X (T) and then X <= Box_X (T) + Gdouble (Box_W)
           and then Y >= Box_Y (T) and then Y <= Box_Y (T) + Gdouble (Box_H)
         then
            return T;
         end if;
      end loop;
      return No_Tech;
   end Tech_At;

   function Tree_Draw
     (Self : access Gtk_Widget_Record'Class; Cr : Cairo.Cairo_Context)
      return Boolean
   is
      pragma Unreferenced (Self);
      use Cairo;
      PR : Player_Rec renames G.Players (Human);
   begin
      Render.Set_RGB (Cr, 0.12, 0.13, 0.16);
      Paint (Cr);
      --  links
      for T in Real_Tech loop
         declare
            procedure Link (R : Tech_Kind) is
               X1, Y1, X2, Y2 : Gdouble;
            begin
               if R = No_Tech then
                  return;
               end if;
               X1 := Box_X (R) + Gdouble (Box_W);
               Y1 := Box_Y (R) + Gdouble (Box_H) / 2.0;
               X2 := Box_X (T);
               Y2 := Box_Y (T) + Gdouble (Box_H) / 2.0;
               if T = Tree_Hover or else R = Tree_Hover then
                  Render.Set_RGB (Cr, 1.0, 0.85, 0.2);
                  Set_Line_Width (Cr, 2.5);
               elsif Has_Tech (Human, R) then
                  Render.Set_RGB (Cr, 0.45, 0.65, 0.45);
                  Set_Line_Width (Cr, 1.2);
               else
                  Render.Set_RGB (Cr, 0.4, 0.4, 0.45);
                  Set_Line_Width (Cr, 1.0);
               end if;
               Move_To (Cr, X1, Y1);
               Curve_To (Cr, X1 + Gdouble (Gap_X) / 2.0, Y1,
                         X2 - Gdouble (Gap_X) / 2.0, Y2, X2, Y2);
               Stroke (Cr);
            end Link;
         begin
            Link (Tech_Table (T).Req1);
            Link (Tech_Table (T).Req2);
         end;
      end loop;
      --  boxes
      Select_Font_Face (Cr, "Sans", Cairo_Font_Slant_Normal,
                        Cairo_Font_Weight_Bold);
      Set_Font_Size (Cr, 11.0);
      for T in Real_Tech loop
         declare
            X : constant Gdouble := Box_X (T);
            Y : constant Gdouble := Box_Y (T);
         begin
            if Has_Tech (Human, T) then
               Render.Set_RGB (Cr, 0.25, 0.55, 0.25);
            elsif T = PR.Researching then
               Render.Set_RGB (Cr, 0.85, 0.55, 0.1);
            elsif Can_Research (Human, T) then
               Render.Set_RGB (Cr, 0.75, 0.70, 0.25);
            else
               Render.Set_RGB (Cr, 0.30, 0.31, 0.35);
            end if;
            Rectangle (Cr, X, Y, Gdouble (Box_W), Gdouble (Box_H));
            Fill_Preserve (Cr);
            if T = Tree_Hover then
               Render.Set_RGB (Cr, 1.0, 0.9, 0.3);
               Set_Line_Width (Cr, 2.5);
            else
               Render.Set_RGB (Cr, 0.0, 0.0, 0.0);
               Set_Line_Width (Cr, 1.0);
            end if;
            Stroke (Cr);
            if Has_Tech (Human, T) or else Can_Research (Human, T)
              or else T = PR.Researching
            then
               Render.Set_RGB (Cr, 0.0, 0.0, 0.0);
            else
               Render.Set_RGB (Cr, 0.75, 0.75, 0.78);
            end if;
            Render.Text_Centered (Cr, X + Gdouble (Box_W) / 2.0,
                                  Y + Gdouble (Box_H) / 2.0,
                                  Img (Tech_Table (T).Name));
         end;
      end loop;
      return True;
   exception
      when E : others =>
         Report_Error (E, Popup => False);
         return True;
   end Tree_Draw;

   procedure Tree_Describe (T : Tech_Kind) is
      PR : Player_Rec renames G.Players (Human);
   begin
      if T = No_Tech then
         Tree_Info.Set_Markup
           ("<b>Green</b>: known.  <b>Yellow</b>: can be researched now "
            & "(click to choose).  <b>Orange</b>: current research.  "
            & "Researching: " & (if PR.Researching = No_Tech then "nothing"
                                 else Img (Tech_Table (PR.Researching).Name)));
         return;
      end if;
      Tree_Info.Set_Text
        (Img (Tech_Table (T).Name)
         & (if Has_Tech (Human, T) then " (known)"
            elsif Can_Research (Human, T) then " (click to research)"
            else "")
         & ". Requires: "
         & (if Tech_Table (T).Req1 = No_Tech then "nothing"
            else Img (Tech_Table (Tech_Table (T).Req1).Name))
         & (if Tech_Table (T).Req2 = No_Tech then ""
            else " and " & Img (Tech_Table (Tech_Table (T).Req2).Name))
         & ". Allows: " & Enables (T) & ".");
   end Tree_Describe;

   function Tree_Motion
     (Self : access Gtk_Widget_Record'Class;
      Event : Gdk.Event.Gdk_Event_Motion) return Boolean
   is
      pragma Unreferenced (Self);
      T : constant Tech_Kind := Tech_At (Event.X, Event.Y);
   begin
      if T /= Tree_Hover then
         Tree_Hover := T;
         Tree_Describe (T);
         Tree_Area.Queue_Draw;
      end if;
      return True;
   end Tree_Motion;

   function Tree_Click
     (Self : access Gtk_Widget_Record'Class;
      Event : Gdk.Event.Gdk_Event_Button) return Boolean
   is
      pragma Unreferenced (Self);
      T : constant Tech_Kind := Tech_At (Event.X, Event.Y);
   begin
      if T /= No_Tech and then Can_Research (Human, T) then
         G.Players (Human).Researching := T;
         Tree_Describe (No_Tech);
         Tree_Area.Queue_Draw;
         Changed;
      end if;
      return True;
   exception
      when E : others =>
         Report_Error (E, Popup => True);
         return True;
   end Tree_Click;

   procedure Tech_Tree_Dialog is
      D  : constant Gtk_Dialog := New_Dialog ("Technology Tree");
      SW : Gtk_Scrolled_Window;
      R  : Gtk_Response_Type;
      pragma Unreferenced (R);
   begin
      Layout_Tree;
      D.Set_Default_Size (1100, 640);
      Tree_Info := Make_Label ("", Markup => True);
      Tree_Info.Set_Size_Request (1000, 40);
      D.Get_Content_Area.Pack_Start (Tree_Info, False, False, 4);
      Gtk_New (SW);
      SW.Set_Policy (Policy_Automatic, Policy_Automatic);
      D.Get_Content_Area.Pack_Start (SW, True, True, 0);
      Gtk_New (Tree_Area);
      Tree_Area.Set_Size_Request
        (Gint (20 + Tree_Cols * (Box_W + Gap_X)),
         Gint (20 + Tree_Rows * (Box_H + Gap_Y)));
      declare
         use type Gdk.Event.Gdk_Event_Mask;
      begin
         Tree_Area.Add_Events (Gdk.Event.Button_Press_Mask
                               or Gdk.Event.Pointer_Motion_Mask);
      end;
      Tree_Area.On_Draw (Tree_Draw'Access);
      Tree_Area.On_Motion_Notify_Event (Tree_Motion'Access);
      Tree_Area.On_Button_Press_Event (Tree_Click'Access);
      SW.Add (Tree_Area);
      Tree_Hover := No_Tech;
      Tree_Describe (No_Tech);
      Add_Close (D);
      D.Show_All;
      R := D.Run;
      D.Destroy;
   end Tech_Tree_Dialog;

   ------------------------------------------------------------------
   --  History graph
   ------------------------------------------------------------------
   Hist_Area   : Gtk_Drawing_Area;
   Hist_Combo  : Gtk_Combo_Box_Text;
   Hist_Metric : Metric_Kind := Score_M;

   function Shown (P : Player_Index) return Boolean is
     (P = Human
      or else (P <= G.Num_Players
               and then G.Players (Human).Relations (P) /= No_Contact));

   function Hist_Draw
     (Self : access Gtk_Widget_Record'Class; Cr : Cairo.Cairo_Context)
      return Boolean
   is
      pragma Unreferenced (Self);
      use Cairo;
      W     : constant Gdouble := Gdouble (Hist_Area.Get_Allocated_Width);
      H     : constant Gdouble := Gdouble (Hist_Area.Get_Allocated_Height);
      Left  : constant Gdouble := 50.0;
      Right : constant Gdouble := 130.0;
      Top   : constant Gdouble := 15.0;
      Bot   : constant Gdouble := 30.0;
      Last  : constant Natural := Natural'Min (G.Turn, History_Turns - 1);
      Max_V : Natural := 1;
      Legend_Y : Gdouble := Top + 10.0;

      function PX (T : Natural) return Gdouble is
        (Left + (W - Left - Right) * Gdouble (T)
                / Gdouble (Natural'Max (1, Last)));
      function PY (V : Natural) return Gdouble is
        (H - Bot - (H - Top - Bot) * Gdouble (V) / Gdouble (Max_V));
   begin
      Render.Set_RGB (Cr, 0.10, 0.11, 0.14);
      Paint (Cr);
      for T in 0 .. Last loop
         for P in Player_Index loop
            if Shown (P) then
               Max_V := Natural'Max (Max_V, G.History (T, P, Hist_Metric));
            end if;
         end loop;
      end loop;
      --  grid and axes
      Select_Font_Face (Cr, "Sans", Cairo_Font_Slant_Normal,
                        Cairo_Font_Weight_Normal);
      Set_Font_Size (Cr, 10.0);
      for I in 0 .. 4 loop
         declare
            V : constant Natural := Max_V * I / 4;
         begin
            Render.Set_RGB (Cr, 0.25, 0.26, 0.3);
            Set_Line_Width (Cr, 1.0);
            Move_To (Cr, Left, PY (V));
            Line_To (Cr, W - Right, PY (V));
            Stroke (Cr);
            Render.Set_RGB (Cr, 0.7, 0.7, 0.75);
            Render.Text_Centered (Cr, Left - 22.0, PY (V), Img (V));
         end;
      end loop;
      for I in 0 .. 4 loop
         declare
            T : constant Natural := Last * I / 4;
         begin
            Render.Set_RGB (Cr, 0.7, 0.7, 0.75);
            Render.Text_Centered (Cr, PX (T), H - Bot + 14.0,
                                  Year_String (T));
         end;
      end loop;
      --  one line per civilization
      for P in Player_Index loop
         if Shown (P) then
            Render.Set_Player_Color (Cr, P);
            Set_Line_Width (Cr, (if P = Human then 3.0 else 1.8));
            Move_To (Cr, PX (0), PY (G.History (0, P, Hist_Metric)));
            for T in 1 .. Last loop
               Line_To (Cr, PX (T), PY (G.History (T, P, Hist_Metric)));
            end loop;
            Stroke (Cr);
            Rectangle (Cr, W - Right + 12.0, Legend_Y - 5.0, 12.0, 10.0);
            Cairo.Fill (Cr);
            Render.Set_RGB (Cr, 0.9, 0.9, 0.92);
            Move_To (Cr, W - Right + 30.0, Legend_Y + 4.0);
            Show_Text (Cr, Civ_Name (P)
                       & (if G.Players (P).Alive then "" else " (gone)"));
            Legend_Y := Legend_Y + 18.0;
         end if;
      end loop;
      return True;
   exception
      when E : others =>
         Report_Error (E, Popup => False);
         return True;
   end Hist_Draw;

   procedure Hist_Changed
     (Self : access Gtk.Combo_Box.Gtk_Combo_Box_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Hist_Combo.Get_Active >= 0 then
         Hist_Metric := Metric_Kind'Val (Hist_Combo.Get_Active);
         Hist_Area.Queue_Draw;
      end if;
   end Hist_Changed;

   procedure History_Dialog is
      D : constant Gtk_Dialog := New_Dialog ("History");
      R : Gtk_Response_Type;
      pragma Unreferenced (R);
   begin
      Game_Flow.Record_History;   --  include the current turn
      Gtk_New (Hist_Combo);
      Hist_Combo.Append_Text ("Score");
      Hist_Combo.Append_Text ("Technologies");
      Hist_Combo.Append_Text ("Military strength");
      Hist_Combo.Append_Text ("Cities");
      Hist_Combo.Set_Active (Gint (Metric_Kind'Pos (Hist_Metric)));
      Hist_Combo.On_Changed (Hist_Changed'Access);
      D.Get_Content_Area.Pack_Start (Hist_Combo, False, False, 4);
      Gtk_New (Hist_Area);
      Hist_Area.Set_Size_Request (760, 400);
      Hist_Area.On_Draw (Hist_Draw'Access);
      D.Get_Content_Area.Pack_Start (Hist_Area, True, True, 4);
      D.Get_Content_Area.Pack_Start
        (Make_Label ("Only civilizations you have met are shown."),
         False, False, 2);
      Add_Close (D);
      D.Show_All;
      R := D.Run;
      D.Destroy;
   end History_Dialog;

   ------------------------------------------------------------------
   --  Demographics
   ------------------------------------------------------------------
   type Demo_Kind is
     (Population, Land, Economy, Production, Army, Literacy, Science,
      Treasury);

   function Demo_Value (P : Player_Index; K : Demo_Kind) return Integer is
      N, M : Integer := 0;
      S    : City_Stats;
   begin
      case K is
         when Population =>
            for C in City_Index loop
               if G.Cities (C).Alive and then G.Cities (C).Owner = P then
                  N := N + G.Cities (C).Size * (G.Cities (C).Size + 1) * 5;
               end if;
            end loop;
            return N;   --  thousands of people
         when Land =>
            for X in 0 .. Map_W - 1 loop
               for Y in 0 .. Map_H - 1 loop
                  if G.Map (X, Y).Terrain /= Ocean then
                     declare
                        C : constant City_Id := Nearest_City (P, X, Y);
                     begin
                        if C /= No_City
                          and then Dist (X, Y, G.Cities (C).X, G.Cities (C).Y)
                            <= 2
                        then
                           N := N + 1;
                        end if;
                     end;
                  end if;
               end loop;
            end loop;
            return N;
         when Economy | Production =>
            for C in City_Index loop
               if G.Cities (C).Alive and then G.Cities (C).Owner = P then
                  S := Compute (C);
                  N := N + (if K = Economy then S.Trade else S.Shields);
               end if;
            end loop;
            return N;
         when Army =>
            for U in Unit_Index loop
               if G.Units (U).Alive and then G.Units (U).Owner = P
                 and then Is_Military (U)
               then
                  N := N + 1;
               end if;
            end loop;
            return N;
         when Literacy =>
            for C in City_Index loop
               if G.Cities (C).Alive and then G.Cities (C).Owner = P then
                  M := M + G.Cities (C).Size;
                  if Has_Building (C, Library) then
                     N := N + G.Cities (C).Size;
                  end if;
               end if;
            end loop;
            return (if M = 0 then 0 else 100 * N / M);
         when Science =>
            return Known_Count (P);
         when Treasury =>
            return G.Players (P).Gold;
      end case;
   end Demo_Value;

   function Demo_Name (K : Demo_Kind) return String is
   begin
      case K is
         when Population => return "Population (thousands)";
         when Land       => return "Land area (tiles)";
         when Economy    => return "Trade per turn";
         when Production => return "Shields per turn";
         when Army       => return "Military units";
         when Literacy   => return "Literacy (%)";
         when Science    => return "Technologies";
         when Treasury   => return "Treasury (gold)";
      end case;
   end Demo_Name;

   procedure Demographics_Dialog is
      D    : constant Gtk_Dialog := New_Dialog ("Demographics");
      Grid : Gtk_Grid;
      R    : Gtk_Response_Type;
      pragma Unreferenced (R);

      procedure Cell (Text : String; Col, Row : Gint; Bold : Boolean := False)
      is
         L : constant Gtk_Label :=
           Make_Label ((if Bold then "<b>" & Text & "</b>" else Text),
                       Markup => True);
      begin
         L.Set_Line_Wrap (False);
         Grid.Attach (L, Col, Row);
      end Cell;
   begin
      Gtk_New (Grid);
      Grid.Set_Column_Spacing (18);
      Grid.Set_Row_Spacing (6);
      Cell ("", 0, 0);
      Cell ("You", 1, 0, True);
      Cell ("Rank", 2, 0, True);
      Cell ("Best", 3, 0, True);
      Cell ("Average", 4, 0, True);
      for K in Demo_Kind loop
         declare
            Row    : constant Gint := Gint (Demo_Kind'Pos (K)) + 1;
            Mine   : constant Integer := Demo_Value (Human, K);
            Rank   : Positive := 1;
            Civs   : Natural := 0;
            Total  : Integer := 0;
            Best   : Integer := Integer'First;
            Best_P : Player_Index := Human;
         begin
            for P in 1 .. G.Num_Players loop
               if G.Players (P).Alive then
                  declare
                     V : constant Integer := Demo_Value (P, K);
                  begin
                     Civs := Civs + 1;
                     Total := Total + V;
                     if V > Mine then
                        Rank := Rank + 1;
                     end if;
                     if V > Best then
                        Best := V;
                        Best_P := P;
                     end if;
                  end;
               end if;
            end loop;
            Cell (Demo_Name (K), 0, Row, True);
            Cell (Img (Mine), 1, Row);
            Cell (Img (Rank) & " of " & Img (Civs), 2, Row);
            Cell (Img (Best) & "  ("
                  & (if Shown (Best_P) then Civ_Name (Best_P) else "unknown")
                  & ")", 3, Row);
            Cell (Img (Total / Integer'Max (1, Civs)), 4, Row);
         end;
      end loop;
      D.Get_Content_Area.Pack_Start (Grid, False, False, 8);
      Add_Close (D);
      D.Show_All;
      R := D.Run;
      D.Destroy;
   end Demographics_Dialog;

end UI_Dialogs;
