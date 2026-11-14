--  Turn sequencing and save/load.

package Game_Flow is

   --  Runs all computer players and starts the next human turn.
   procedure End_Human_Turn;

   type Outcome is
     (Playing, Victory, Defeat, Time_Up, Space_Victory, Space_Defeat);
   function Status return Outcome;

   function Save_Game (Path : String) return Boolean;
   function Load_Game (Path : String) return Boolean;

end Game_Flow;
