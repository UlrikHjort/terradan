with Ada.Text_IO;
with Sound;
procedure Sound_Main is
begin
   Sound.Init;
   Ada.Text_IO.Put_Line ("sound available: " & Boolean'Image (Sound.Available));
end Sound_Main;
