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
