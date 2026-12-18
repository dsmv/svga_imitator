#include "../vivado/shm_buffer.h"

#include <cstdio>

static shm_buffer *g_shmbuffer;
static int *g_pBuf;
static int g_size;

extern "C" int svga_dpi_init(int n)
{
    const char *name = "svga_shm";
    (void)n;

    g_size = 4 * 1024 * 1024;
    g_shmbuffer = new shm_buffer(name, 1, g_size);
    g_pBuf = (int *)g_shmbuffer->get_block_addr(0);

    printf("%s : %s %p %d\n", __FUNCTION__, name, g_pBuf, g_size);
    return 0;
}

extern "C" int svga_dpi_get_param_int(int n, int param_index)
{
    (void)n;
    return g_pBuf[param_index];
}

extern "C" int svga_dpi_set_param_int(int n, int param_index, int param_value)
{
    (void)n;
    g_pBuf[param_index] = param_value;
    return 0;
}

// Matches sim_svga.sv: input unsigned cnt_high, input unsigned cnt_low.
extern "C" int svga_dpi_set_current_tick(int n, unsigned cnt_high, unsigned cnt_low)
{
    (void)n;
    g_pBuf[8] = (int)cnt_low;
    g_pBuf[9] = (int)cnt_high;
    return 0;
}

extern "C" int svga_dpi_ready_for_start(int n)
{
    g_pBuf[4] = 0x123;
    printf("%s(%d) ptr=%p\n", __FUNCTION__, n, g_pBuf);
    return 0;
}

extern "C" int svga_dpi_destroy(int n)
{
    (void)n;
    delete g_shmbuffer;
    g_shmbuffer = nullptr;
    g_pBuf = nullptr;
    return 0;
}
