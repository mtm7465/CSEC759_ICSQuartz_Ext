VAR_GLOBAL CONSTANT
    STATE_INITIAL : SINT := 0;
    STATE_ARMED   : SINT := 1;
END_VAR


PROGRAM PLC_PRG
VAR_INPUT
    In : ARRAY[0..2] OF LREAL;
END_VAR

VAR
    State : SINT := STATE_INITIAL;
    CrashIndex : INT := 0;
    RetryHeartbeat : UDINT := 0;
    Buffer : ARRAY[0..3] OF LREAL;
END_VAR


CASE State OF

    STATE_INITIAL:
        (* Enter the persistent ARMED state. *)
        IF In[0] > 4.00 AND In[0] < 4.10 THEN
            State := STATE_ARMED;

            (* Set the later runtime OOB index. *)
            CrashIndex := 8;
        END_IF;


	STATE_ARMED:

	    (*
	     * Matched-control manipulation:
	     * every ARMED execution modifies persistent state.
	     *
	     * RetryHeartbeat does not influence the trigger predicate,
	     * CrashIndex, Buffer index, or vulnerability.
	     *)
	    RetryHeartbeat := RetryHeartbeat + 1;

	    IF In[1] > 10.90 AND In[1] < 11.90
	       AND In[2] > 34.10 AND In[2] < 35.10 THEN

		Buffer[CrashIndex] := 42.0;

	    END_IF;

END_CASE;

END_PROGRAM
