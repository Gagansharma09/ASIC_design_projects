 load vectors                  start / abort
      |                             |
      v                             v
+-------------+  vector   +------------------+  pin_o, pin_oe
| pattern_mem |---------->| pattern_sequencer|----------------> chip
| 1024 x 128  |<----------|                  |
+-------------+  address  +------------------+
                             | sample, expected,
                             | mask, vector address
                             v
                          +------------------+  pin_i
        results <---------| response_checker |<--------------- chip
                          +------------------+
