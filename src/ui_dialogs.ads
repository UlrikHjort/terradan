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

--  Modal dialogs: city screen, research, taxes, government, diplomacy,
--  reports and simple message boxes.

with Gtk.Window;
with Ada.Exceptions;
with Civ_Types; use Civ_Types;
with Setup;

package UI_Dialogs is

   Main_Window : Gtk.Window.Gtk_Window := null;

   --  Called after a dialog changed the game, so the main view refreshes.
   type Refresh_Proc is access procedure;
   On_Change : Refresh_Proc := null;

   procedure Info (Text : String);

   --  Forget per-game UI state (e.g. who you already talked to this turn)
   --  after a new game or a load.
   procedure Reset_Game_Session;

   --  Last-resort handler for unexpected errors in event callbacks: logs
   --  the error and (a few times per session) tells the player.
   procedure Report_Error (E : Ada.Exceptions.Exception_Occurrence;
                           Popup : Boolean := True);

   --  File chooser in the save directory; "" if cancelled.
   function Choose_Save_File (For_Save : Boolean; Suggested : String := "")
     return String;
   function Ask (Text : String) return Boolean;

   --  Returns False if the player chose to quit.
   function New_Game_Dialog (Opt : out Setup.Game_Options) return Boolean;

   --  Diplomat or spy at a foreign city: 0 = cancel, else action pos + 1.
   function Diplomat_Dialog (U : Unit_Id; C : City_Id) return Natural;

   --  Caravan arrives in a city: 0 keep moving, 1 trade route, 2 wonder.
   function Caravan_Dialog
     (U : Unit_Id; C : City_Id; Can_Route, Can_Wonder : Boolean)
      return Natural;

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
   procedure Advisors_Dialog;
   procedure Tech_Tree_Dialog;
   procedure History_Dialog;
   procedure Demographics_Dialog;

end UI_Dialogs;
