-- ***************************************************************************
--                          Ada Empires - Game_Flow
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

--  Turn sequencing and save/load.

package Game_Flow is

   --  Store this turn's statistics for the history graph.
   procedure Record_History;

   --  Runs all computer players and starts the next human turn.
   procedure End_Human_Turn;

   type Outcome is
     (Playing, Victory, Defeat, Time_Up, Space_Victory, Space_Defeat);
   function Status return Outcome;

   --  Directory for saved games (~/.local/share/ada-civ/saves), created
   --  on demand, and the fixed autosave / quicksave files in it.
   function Save_Dir return String;
   function Autosave_Path return String;
   function Quicksave_Path return String;
   Autosave_Every   : constant := 5;      --  turns
   Autosave_Enabled : Boolean := True;

   function Save_Game (Path : String) return Boolean;
   function Load_Game (Path : String) return Boolean;

end Game_Flow;
