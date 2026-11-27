#pragma once

#include "svdpi.h"

#ifdef __cplusplus
extern "C" {
#endif

int svga_dpi_init(int n);
int svga_dpi_get_param_int(int n, int param_index);
int svga_dpi_set_param_int(int n, int param_index, int param_value);
int svga_dpi_set_current_tick(int n, svLogic cnt_high, svLogic cnt_low);
int svga_dpi_ready_for_start(int n);
int svga_dpi_destroy(int n);

#ifdef __cplusplus
}
#endif
