#include <assert.h>

#include "dirt3_adaptive_triggers.m"

int verbose;

static void replay(float packet[38])
{
    const struct sockaddr_in destination = {.sin_family = AF_INET, .sin_port = htons(LOCAL_PORT),
        .sin_addr.s_addr = inet_addr(LOCAL_IP)};
    assert(dirt3_adaptive_triggers_send(packet, 38 * sizeof(float),
        (const struct sockaddr *)&destination, sizeof(destination)));
}

static void test_mapping(void)
{
    atomic_store(&routed, true);
    options = dirt3_trigger_options_default();
    float packet[38] = {
        [0] = 15, [7] = 20, [25] = 19, [26] = 18, [27] = 10, [28] = 9,
        [29] = 0.6f, [31] = 0.9f, [32] = 1, [33] = 3, [35] = -0.5f, [37] = 620,
    };
    float previous = dirt3_set_motion_rpm_ceiling(800);
    replay(packet);
    assert(previous == 0 && telemetry.rpm == 6200 && telemetry.rpm_limit == 8000);
    assert(telemetry.wheel_speed[DIRT3_WHEEL_FL] == 10 && telemetry.wheel_speed[DIRT3_WHEEL_RR] == 18);
    assert(telemetry.throttle == packet[29] && telemetry.handbrake && telemetry.braking_lockup);
    assert(!shifted_pending);
    packet[0] += 0.03f;
    packet[33] = 4;
    replay(packet);
    assert(shifted_pending);
    packet[37] = NAN;
    packet[29] = INFINITY;
    replay(packet);
    assert(!(telemetry.available & (DIRT3_TRIGGER_RPM | DIRT3_TRIGGER_RPM_LIMIT | DIRT3_TRIGGER_THROTTLE)));
}

static void test_independent_styles(void)
{
    last_advance = 100;
    stage_time = 20;
    brake_slip_since = 100;
    shift_until = 100.15;
    shifted_pending = true;
    brake_level = 3;
    engine_effect = (struct trigger_effect){2, 6};
    telemetry = (Dirt3TriggerInput){.speed = 20, .brake = 0.8f,
        .available = DIRT3_TRIGGER_BRAKING_LOCKUP, .braking_lockup = true};
    enabled = true;
    struct controller_output baseline = feedback_at(100.01, true);
    assert(baseline.triggers[0][0] == 0x21 && baseline.triggers[1][0] == 0x21);
    struct controller_output released = feedback_at(100.08, true);
    assert(released.triggers[0][0] == 0x05 && released.triggers[1][0] == 0x21);

    brake_style = STYLE_FORZA;
    options.brake_curve = true;
    assert(feedback_at(100.01, true).triggers[0][0] == 0x01);
    assert(feedback_at(100.08, true).triggers[0][0] == 0x05);

    brake_style = STYLE_OFF;
    options.brake_curve = false;
    assert(feedback_at(100.01, true).triggers[0][0] == 0x21);
    assert(feedback_at(100.08, true).triggers[0][0] == 0x05);

    pulse_style = STYLE_FORZA;
    options.abs_pulse = true;
    assert(feedback_at(100.08, true).triggers[0][0] == 0x06);
    shift_style = STYLE_FORZA;
    options.shift_thump = true;
    shifted_pending = true;
    struct controller_output shift = feedback_at(100.01, true);
    assert(shift.triggers[0][0] == 0x06 && shift.triggers[1][0] == 0x06);
    struct controller_output after = feedback_at(100.16, true);
    assert(after.triggers[0][0] == 0x06 && after.triggers[1][0] == 0x21);
    assert(!triggers_active(&(struct controller_output){.triggers = {{0x05}, {0x05}}}));
    struct controller_output paused = feedback_at(100.26, true);
    assert(!triggers_active(&paused));
    struct controller_output inactive = feedback_at(100.01, false);
    assert(!triggers_active(&inactive));
}

static void test_report_layout(void)
{
    uint8_t bytes[78];
    struct controller_output output = off;
    output.triggers[1][0] = 0x06;
    output.shift_lights = output.mic_light = output.mic_on = true;
    memcpy(output.lights, (const uint8_t[]){25, 50, 75, 4, 2}, 5);
    assert(encode_report(bytes, &output, true, false, 48, 0) == 48);
    assert(bytes[0] == 0x02 && bytes[1] == 0x0c && bytes[2] == 0x15);
    assert(bytes[9] == 1 && bytes[11] == 0x06 && bytes[22] == 0x05);
    assert(bytes[39] == 1 && bytes[43] == 2 && bytes[44] == 4 && bytes[47] == 75);
    assert(encode_report(bytes, &output, false, true, 0, 7) == 78);
    assert(bytes[0] == 0x31 && bytes[1] == 0x70 && bytes[2] == 0x10 && bytes[3] == 0 && bytes[4] == 0x15);
    uint32_t expected = (uint32_t)crc32(0, (const uint8_t[]){0xa2}, 1);
    expected = (uint32_t)crc32(expected, bytes, 74);
    for (unsigned index = 0; index < 4; ++index)
        assert(bytes[74 + index] == (uint8_t)(expected >> (8 * index)));
    applied = output;
    assert(encode_report(bytes, &off, true, false, 64, 0) == 64);
    assert(bytes[9] == 0 && bytes[11] == 0x05 && bytes[22] == 0x05);
    assert(bytes[44] == 0 && bytes[45] == 10 && bytes[46] == 10 && bytes[47] == 10);
}

int main(void)
{
    test_mapping();
    test_independent_styles();
    test_report_layout();
    puts("DiRT 3 motion mapping, independent DualSense effects and USB/Bluetooth reports passed.");
}
