// Original synthetic placeholder. Write mono signed 16-bit PCM at 24000 Hz to stdout.
#include <math.h>
#include <stdint.h>
#include <stdio.h>

int main(void) {
    const int rate = 24000;
    uint32_t noise = 56;
    double phase = 0, breath = 0, soft = 0, slower = 0;
    for (int i = 0; i < 900 * rate; ++i) {
        double t = (double)i / rate;
        breath += 2*M_PI * (0.245 + 0.018*sin(t*0.31) + 0.01*sin(t*0.13)) / rate;
        double flow = sin(breath);
        phase += 2*M_PI * (25.5 + flow*1.2 + 0.45*sin(t*2.1) + 0.11*sin(t*7.9)) / rate;
        noise = 1664525u * noise + 1013904223u;
        soft += 0.19 * ((double)noise / UINT32_MAX - 0.5 - soft);
        slower += 0.03 * (soft - slower);
        double rumble = 0;
        for (int k = 2; k <= 12; ++k)
            rumble += sin(phase*k + 0.22*k*k) * exp(-0.10*(k-5)*(k-5));
        double texture = (soft-slower) * (1.4 + 0.85*cos(phase));
        double volume = (0.33 + 0.67*sqrt(fabs(flow))) * (1 + 0.09*flow);
        double fade = fmin(1, t/2) * fmin(1, (900-t)/45);
        int16_t value = (int16_t)((rumble + 3*texture) * volume * fade * 1375);
        if (fwrite(&value, sizeof value, 1, stdout) != 1) return 1;
    }
    return 0;
}
