with Ada.Environment_Variables;

package body Test_Paths is
   function Temp_File (Name : String) return String is
      Dir : constant String :=
        (if Ada.Environment_Variables.Exists ("TMPDIR")
           and then Ada.Environment_Variables.Value ("TMPDIR") /= ""
         then Ada.Environment_Variables.Value ("TMPDIR")
         else "/tmp");
   begin
      return Dir & "/ada-empires-" & Name;
   end Temp_File;
end Test_Paths;
