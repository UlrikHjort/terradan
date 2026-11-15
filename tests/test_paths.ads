--  Where the tests put their scratch files.
package Test_Paths is
   --  Name inside $TMPDIR (or /tmp), prefixed so it is easy to recognise.
   function Temp_File (Name : String) return String;
end Test_Paths;
