with Ada.Text_IO; use Ada.Text_IO;

procedure Main is
   package Integers is new Ada.Text_IO.Integer_IO (Integer);
   type Temperature is (Low, High);
   package Temperatures is new Ada.Text_IO.Enumeration_IO (Temperature);

   type Event_Kind is (Registered, Switched, Entered, Exited);
   type Event is record
      Kind : Event_Kind;
      Id   : Positive;
      Mode : Temperature;
   end record;
   type Event_Log is array (Positive range <>) of Event;
   type Mode_List is array (Positive range <>) of Temperature;

   Capacity, Total : Positive;
begin
   Integers.Get (Capacity);
   Integers.Get (Total);

   declare
      subtype Ticket is Positive range 1 .. Total;
      Log : Event_Log (1 .. 4 * Total);

      protected Chamber is
         procedure Register (Id : Positive; Mode : Temperature; Number : out Ticket);
         entry Enter (Ticket) (Id : Positive);
         procedure Leave (Id : Positive);
         procedure Summary (Events, Processed, Peak : out Natural);
      private
         procedure Record_Event (Kind : Event_Kind; Id : Positive; Mode : Temperature);
         Requested : Mode_List (Ticket);
         Tail      : Natural := 0;
         Admitted  : Natural := 0;
         Occupied  : Natural := 0;
         Finished  : Natural := 0;
         Maximum   : Natural := 0;
         Event_Count : Natural := 0;
         Current   : Temperature := Low;
         Has_Mode  : Boolean := False;
      end Chamber;

      protected body Chamber is
         procedure Record_Event (Kind : Event_Kind; Id : Positive; Mode : Temperature) is
         begin
            Event_Count := Event_Count + 1;
            Log (Event_Count) := (Kind, Id, Mode);
         end Record_Event;

         procedure Register (Id : Positive; Mode : Temperature; Number : out Ticket) is
         begin
            Tail := Tail + 1;
            Number := Tail;
            Requested (Number) := Mode;
            Record_Event (Registered, Id, Mode);
         end Register;

         entry Enter (for Number in Ticket) (Id : Positive)
           when Number <= Tail and then Number = Admitted + 1
           and then Occupied < Capacity
           and then (Occupied = 0 or else Current = Requested (Number))
         is
         begin
            if not Has_Mode or else Current /= Requested (Number) then
               Current := Requested (Number);
               Has_Mode := True;
               Record_Event (Switched, Id, Current);
            end if;
            Admitted := Number;
            Occupied := Occupied + 1;
            Maximum := Natural'Max (Maximum, Occupied);
            Record_Event (Entered, Id, Current);
         end Enter;

         procedure Leave (Id : Positive) is
         begin
            Occupied := Occupied - 1;
            Finished := Finished + 1;
            Record_Event (Exited, Id, Current);
         end Leave;

         procedure Summary (Events, Processed, Peak : out Natural) is
         begin
            Events := Event_Count;
            Processed := Finished;
            Peak := Maximum;
         end Summary;
      end Chamber;

      Events, Processed, Peak : Natural;
   begin
      declare
         task type Sample (Id : Positive; Mode : Temperature; Millis : Positive);
         type Sample_Access is access Sample;

         task body Sample is
            Number : Ticket;
         begin
            Chamber.Register (Id, Mode, Number);
            Chamber.Enter (Number) (Id);
            delay Duration (Millis) / 1_000;
            Chamber.Leave (Id);
         end Sample;

         Samples : array (Ticket) of Sample_Access;
         Id, Millis : Positive;
         Mode : Temperature;
      begin
         for Number in Ticket loop
            Integers.Get (Id);
            Temperatures.Get (Mode);
            Integers.Get (Millis);
            Samples (Number) := new Sample (Id, Mode, Millis);
         end loop;
      end;

      Chamber.Summary (Events, Processed, Peak);
      for Index in 1 .. Events loop
         declare
            Item : Event renames Log (Index);
         begin
            if Item.Kind = Switched then
               Put_Line ("MODE " & Temperature'Image (Item.Mode));
            else
               Put (Event_Kind'Image (Item.Kind) & " ");
               Integers.Put (Item.Id, Width => 0);
               Put_Line (" " & Temperature'Image (Item.Mode));
            end if;
         end;
      end loop;
      Put ("PROCESSED ");
      Integers.Put (Processed, Width => 0);
      New_Line;
      Put ("PEAK ");
      Integers.Put (Peak, Width => 0);
      New_Line;
   end;
end Main;
