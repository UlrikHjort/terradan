--  Modal dialogs: city screen, research, taxes, government, diplomacy,
--  reports and simple message boxes.

with Gtk.Window;
with Civ_Types; use Civ_Types;

package UI_Dialogs is

   Main_Window : Gtk.Window.Gtk_Window := null;

   --  Called after a dialog changed the game, so the main view refreshes.
   type Refresh_Proc is access procedure;
   On_Change : Refresh_Proc := null;

   procedure Info (Text : String);
   function Ask (Text : String) return Boolean;

   type New_Game_Options is record
      Ok         : Boolean := False;
      Civ        : Positive := 1;
      Opponents  : Positive := 4;
      Difficulty : Natural := 1;
   end record;
   function New_Game_Dialog return New_Game_Options;

   --  Set by the city screen's "Activate units" button.
   Activated_City : City_Id := No_City;

   procedure City_Dialog (C : City_Id);
   procedure Research_Dialog;
   procedure Tax_Dialog;
   procedure Revolution_Dialog;
   procedure Diplomacy_Dialog;
   procedure Cities_Report;
   procedure Civ_Report;
   procedure Help_Dialog;

end UI_Dialogs;
