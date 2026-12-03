#include "dirt3_audio_haptics.h"

#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <time.h>

static void wait_ms(unsigned milliseconds)
{
    struct timespec time = {(time_t)(milliseconds / 1000), (long)(milliseconds % 1000) * 1000000};
    nanosleep(&time, NULL);
}

int main(void)
{
    const struct dirt3_pcm_format stereo16 = {DIRT3_PCM_S16, 2, 4};
    const struct dirt3_pcm_format mono32 = {DIRT3_PCM_S32, 1, 4};
    const struct dirt3_pcm_format stereo_float = {DIRT3_PCM_F32, 2, 8};
    const struct dirt3_pcm_format padded = {DIRT3_PCM_F32, 2, 12};
    const int16_t stereo[] = {8192, 4096, -8192, -4096, 8192, 4096, -8192, -4096};
    const int32_t mono[] = {1 << 29, -(1 << 29), 1 << 29, -(1 << 29)};
    const float malformed[] = {NAN, INFINITY, NAN, -INFINITY};
    float levels[2] = {0, 0};

    dirt3_audio_haptics_configure(false, 100);
    dirt3_audio_haptics_note_race_tick();
    assert(dirt3_audio_haptics_add_source() == 0);
    dirt3_audio_haptics_submit(0, &stereo16, stereo, NULL, sizeof stereo);
    assert(!dirt3_audio_haptics_enabled() && !dirt3_audio_haptics_levels(levels));

    dirt3_audio_haptics_configure(true, 100);
    unsigned first = dirt3_audio_haptics_add_source();
    unsigned second = dirt3_audio_haptics_add_source();
    assert(first != 0 && second != 0 && first != second);
    dirt3_audio_haptics_stop_race();
    dirt3_audio_haptics_submit(first, &stereo16, stereo, NULL, sizeof stereo);
    assert(dirt3_audio_haptics_enabled() && !dirt3_audio_haptics_levels(levels));
    dirt3_audio_haptics_note_race_tick();
    dirt3_audio_haptics_submit(first, &stereo16, stereo, NULL, sizeof stereo);
    assert(dirt3_audio_haptics_levels(levels));
    assert(fabsf(levels[0] - 0.484f) < 0.0001f);
    assert(fabsf(levels[1] - 0.234f) < 0.0001f);

    dirt3_audio_haptics_submit(second, &stereo_float, malformed, NULL, sizeof malformed);
    assert(dirt3_audio_haptics_levels(levels) && fabsf(levels[0] - 0.484f) < 0.0001f);
    dirt3_audio_haptics_submit(second, &mono32, mono, NULL, sizeof mono);
    assert(dirt3_audio_haptics_levels(levels) && levels[0] > 0.54f && levels[1] > 0.33f);
    dirt3_audio_haptics_clear_source(first);
    assert(dirt3_audio_haptics_levels(levels) && levels[0] == levels[1]);
    dirt3_audio_haptics_submit(second, &padded, malformed, NULL, sizeof malformed);
    assert(dirt3_audio_haptics_levels(levels));
    dirt3_audio_haptics_submit(second, &stereo_float, malformed, NULL, sizeof malformed);
    assert(!dirt3_audio_haptics_levels(levels));

    const struct dirt3_pcm_format planar_float = {DIRT3_PCM_F32, 2, 4};
    const float left[] = {0.25f, -0.25f}, right[] = {0.1f, 0.2f};
    dirt3_audio_haptics_submit(first, &planar_float, left, right, sizeof left);
    assert(dirt3_audio_haptics_levels(levels) && levels[0] > levels[1]);
    dirt3_audio_haptics_clear_source(first);

    dirt3_audio_haptics_configure(true, 500);
    dirt3_audio_haptics_submit(first, &stereo16, stereo, NULL, sizeof stereo);
    assert(dirt3_audio_haptics_levels(levels) && levels[0] == 1.f && levels[1] == 1.f);
    wait_ms(170);
    dirt3_audio_haptics_note_race_tick();
    assert(!dirt3_audio_haptics_levels(levels));

    dirt3_audio_haptics_submit(first, &stereo16, stereo, NULL, sizeof stereo);
    assert(dirt3_audio_haptics_levels(levels));
    dirt3_audio_haptics_stop_race();
    assert(!dirt3_audio_haptics_levels(levels));
    dirt3_audio_haptics_note_race_tick();
    assert(!dirt3_audio_haptics_levels(levels));
    wait_ms(265);
    dirt3_audio_haptics_submit(first, &stereo16, stereo, NULL, sizeof stereo);
    assert(!dirt3_audio_haptics_levels(levels));

    puts("Audio haptic PCM, gain, race gating, silence, stale output and pause checks passed.");
}
