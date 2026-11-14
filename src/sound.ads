--  Simple synthesized sound effects, played through an external player
--  (paplay, pw-play or aplay) if one is installed.

package Sound is

   type Effect is
     (Victory_Fx, Defeat_Fx, City_Fx, Tech_Fx, Wonder_Fx, Capture_Fx,
      War_Fx);

   procedure Init;               --  writes the WAV files, finds a player
   function Available return Boolean;
   procedure Play (E : Effect);

   Enabled : Boolean := True;

end Sound;
