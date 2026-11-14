package body Civ_Types is

   function To_Name (S : String) return Name_String is
      R : Name_String := (others => ' ');
      L : constant Natural := Natural'Min (S'Length, Name_Len);
   begin
      R (1 .. L) := S (S'First .. S'First + L - 1);
      return R;
   end To_Name;

   function Img (N : Name_String) return String is
      Last : Natural := Name_Len;
   begin
      while Last > 0 and then N (Last) = ' ' loop
         Last := Last - 1;
      end loop;
      return N (1 .. Last);
   end Img;

   function Img (N : Integer) return String is
      S : constant String := Integer'Image (N);
   begin
      if N < 0 then
         return S;
      else
         return S (S'First + 1 .. S'Last);
      end if;
   end Img;

end Civ_Types;
