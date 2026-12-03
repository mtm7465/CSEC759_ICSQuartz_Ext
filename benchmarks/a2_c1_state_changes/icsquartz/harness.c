#include <stdint.h>
#include <string.h>
#include <stdlib.h>
#include <stdio.h>

#define MIN(a, b) ((a) < (b) ? (a) : (b))


struct PLC_PRG_struct
{
    /* VAR_INPUT */
    double in[3];

    /* Persistent VAR state */
    int8_t State;
    int16_t CrashIndex;
    uint32_t RetryHeartbeat;
    double Buffer[4];
};


/* Persistent fuzzing instance */
struct PLC_PRG_struct PLC_PRG_fuzzer_instance;

unsigned scan_cycle = 0;
unsigned scan_cycle_max = 1000000;


extern "C"
{
    void PLC_PRG(struct PLC_PRG_struct *);
    extern struct PLC_PRG_struct PLC_PRG_instance;

    size_t PLC_PRG_instance_size = sizeof(struct PLC_PRG_struct);
    size_t PLC_PRG_input_size = sizeof(double[3]);
}


/*
 * Everything after the input region is treated as persistent
 * program state by the ICSQuartz scan-cycle observer.
 */
extern "C"
{
    uint8_t *program_state_fresh =
        (uint8_t *)&PLC_PRG_instance.State;

    uint8_t *program_state_start =
        (uint8_t *)&PLC_PRG_fuzzer_instance.State;

    uint8_t *program_state_end =
        (uint8_t *)&PLC_PRG_fuzzer_instance
        + sizeof(struct PLC_PRG_struct);

    unsigned program_state_size =
        program_state_end - program_state_start;
}


extern "C" int LLVMFuzzerTestOneInput(uint8_t *Data, size_t Size)
{
    scan_cycle++;

    /*
     * Clear only the input region.
     * Persistent state is intentionally preserved between executions.
     */
    memset(&PLC_PRG_fuzzer_instance, 0, PLC_PRG_input_size);

    memcpy(
        &PLC_PRG_fuzzer_instance,
        Data,
        MIN(Size, PLC_PRG_input_size)
    );

    PLC_PRG(&PLC_PRG_fuzzer_instance);

    return 0;
}
