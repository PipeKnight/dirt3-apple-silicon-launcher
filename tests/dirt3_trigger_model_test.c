#include "dirt3_trigger_model.h"

#include <assert.h>
#include <math.h>
#include <stdio.h>

static Dirt3TriggerInput driving(void)
{
    return (Dirt3TriggerInput){.active = true, .now = 10, .speed = 30, .gear = 3,
        .available = DIRT3_TRIGGER_THROTTLE | DIRT3_TRIGGER_BRAKING_LOCKUP,
        .throttle = .4f, .brake = .6f};
}

static void test_opt_in_and_brake(void)
{
    Dirt3TriggerState state = {0};
    Dirt3TriggerOptions options = dirt3_trigger_options_default();
    Dirt3TriggerInput motion = driving();
    Dirt3TriggerOutput out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(!out.left_override && !out.right_override && !out.write_shift_lights && !out.write_abs_light);

    options.brake_curve = true;
    motion.brake = .2f;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(out.left_override && out.left_kind == DIRT3_TRIGGER_EFFECT_BRAKE_CURVE);
    assert(out.left[0] == 0x01 && out.left[2] == 18 && !out.right_override);
    motion.brake = 1;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(out.left[2] == 80);

    options.handbrake_boost = true;
    motion.handbrake = true;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(out.left[2] == 80); // no effect until the host supplies the input
    motion.available |= DIRT3_TRIGGER_HANDBRAKE;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(out.left[2] == 140);

    options.brake_wall = true;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(out.left_kind == DIRT3_TRIGGER_EFFECT_BRAKE_WALL);
    assert(out.left[0] == 0x21 && out.left[1] == 0xe0 && out.left[2] == 0x03);

    options.abs_pulse = true;
    options.abs_light = true;
    motion.braking_lockup = true;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(out.left_kind == DIRT3_TRIGGER_EFFECT_ABS);
    assert(out.left[0] == 0x06 && out.left[1] == 10 && out.left[2] == 20);
    assert(out.write_abs_light && out.microphone_light);
    motion.now += .07;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(out.write_abs_light && !out.microphone_light);

    motion.active = false;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(!out.left_override && !out.write_abs_light && out.left[0] == 0x05);
}

static void test_shift_and_wall(void)
{
    Dirt3TriggerState state = {0};
    Dirt3TriggerOptions options = dirt3_trigger_options_default();
    Dirt3TriggerInput motion = driving();
    options.shift_thump = true;
    motion.shifted = true;
    Dirt3TriggerOutput out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(!out.left_override && out.right_kind == DIRT3_TRIGGER_EFFECT_SHIFT);
    assert(out.right[0] == 0x06 && out.right[1] == 10 && out.right[2] == 255);

    motion.shifted = false;
    motion.now += .075;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(out.right_kind == DIRT3_TRIGGER_EFFECT_SHIFT);
    motion.now += .030;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(!out.right_override);

    options.shift_on_brake = true;
    options.end_wall = true;
    motion.brake = 1;
    motion.throttle = 1;
    motion.shifted = true;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(out.left_kind == DIRT3_TRIGGER_EFFECT_SHIFT && out.right_kind == DIRT3_TRIGGER_EFFECT_SHIFT);
    assert(out.left[0] == 0x26 && out.left[1] == 0xff && out.left[2] == 0x03);
    motion.shifted = false;
    motion.now += .15;
    motion.throttle = .90f;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(out.right_kind == DIRT3_TRIGGER_EFFECT_END_WALL);
    assert(out.right[0] == 0x21 && out.right[1] == 0 && out.right[2] == 0x03);
    motion.throttle = .70f;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(!out.right_override);

    motion.shifted = true;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(out.left_kind == DIRT3_TRIGGER_EFFECT_SHIFT);
    motion.shifted = false;
    motion.active = false;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(!out.left_override && !out.right_override);
    motion.active = true;
    motion.throttle = .70f;
    motion.brake = .60f;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(!out.left_override && !out.right_override);
}

static void test_traction(void)
{
    Dirt3TriggerState state = {0};
    Dirt3TriggerOptions options = dirt3_trigger_options_default();
    Dirt3TriggerInput motion = driving();
    options.throttle_curve = true;
    options.wheelspin_buzz = true;
    motion.available |= DIRT3_TRIGGER_WHEEL_SPEED | DIRT3_TRIGGER_DRIVEN_WHEELS | DIRT3_TRIGGER_SURFACE_RUMBLE;
    motion.driven_wheels = (1u << DIRT3_WHEEL_FL) | (1u << DIRT3_WHEEL_FR);
    motion.wheel_speed[DIRT3_WHEEL_RR] = 50;
    Dirt3TriggerOutput out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(out.right_kind == DIRT3_TRIGGER_EFFECT_THROTTLE_CURVE && out.right[2] == 1);

    motion.wheel_speed[DIRT3_WHEEL_FR] = 50;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(out.right_kind == DIRT3_TRIGGER_EFFECT_WHEELSPIN && out.right[1] == 130 && out.right[2] == 3);
    motion.surface_rumble[DIRT3_WHEEL_FR] = .2f;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(out.right[1] == 45 && out.right[2] == 6);
    motion.surface_rumble[DIRT3_WHEEL_FR] = .45f;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(out.right[1] == 15 && out.right[2] == 9);
    motion.available |= DIRT3_TRIGGER_PUDDLE_DEPTH;
    motion.puddle_depth[DIRT3_WHEEL_FR] = .1f;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(out.right[1] == 130 && out.right[2] == 1);

    // Low speed needs rotation or linear wheel speed. No guessed drift without it.
    motion.available &= ~DIRT3_TRIGGER_WHEEL_SPEED;
    motion.speed = .5f;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(out.right_kind == DIRT3_TRIGGER_EFFECT_THROTTLE_CURVE);
    motion.available |= DIRT3_TRIGGER_WHEEL_ROTATION;
    motion.wheel_rotation[DIRT3_WHEEL_FL] = 32;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(out.right_kind == DIRT3_TRIGGER_EFFECT_WHEELSPIN);

    options.idle_buzz = true;
    motion.throttle = .15f;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(out.right_kind == DIRT3_TRIGGER_EFFECT_IDLE && out.right[2] == 30);
    motion.now += .30;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(out.right_kind == DIRT3_TRIGGER_EFFECT_IDLE && out.right[2] == 1);

    motion.throttle = NAN;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(!out.right_override);
}

static void test_redline_and_lights(void)
{
    Dirt3TriggerState state = {0};
    Dirt3TriggerOptions options = dirt3_trigger_options_default();
    Dirt3TriggerInput motion = driving();
    options.redline_buzz = true;
    options.shift_lights = true;
    motion.available |= DIRT3_TRIGGER_RPM;
    motion.rpm = 5000;
    Dirt3TriggerOutput out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(!out.right_override && !out.write_shift_lights);

    motion.available |= DIRT3_TRIGGER_RPM_LIMIT;
    motion.rpm_limit = 6000;
    motion.now = 10.02;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(out.right_kind == DIRT3_TRIGGER_EFFECT_REDLINE && out.right[1] == 30 && out.right[2] == 12);
    assert(out.write_shift_lights && out.red == 77 && out.player_lights == 31);
    motion.now += .10;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(out.write_shift_lights && out.red == 0 && out.player_lights == 0);

    motion.rpm = 4300;
    motion.now += .05;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(out.right_kind == DIRT3_TRIGGER_EFFECT_REDLINE);
    motion.now += .15;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(!out.right_override && out.green > 0 && out.player_lights > 0);

    motion.available |= DIRT3_TRIGGER_CAR_KEY | DIRT3_TRIGGER_POWER;
    motion.throttle = .9f;
    motion.power = 50;
    motion.car_key = 13;
    motion.now = 15;
    (void)dirt3_trigger_evaluate(&state, &options, &motion);
    motion.power = 0;
    motion.now += 1;
    for (unsigned i = 0; i < 3; ++i) {
        motion.rpm = 5450.f + 50.f * i;
        motion.now += 1.01;
        (void)dirt3_trigger_evaluate(&state, &options, &motion);
    }
    assert(state.limiter_count == 3);
    motion.rpm = 5000;
    motion.now += .15;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(!out.right_override); // learned shift point is 5115 RPM
    motion.car_key++;
    out = dirt3_trigger_evaluate(&state, &options, &motion);
    assert(state.limiter_count == 0 && out.right_kind == DIRT3_TRIGGER_EFFECT_REDLINE);
}

int main(void)
{
    test_opt_in_and_brake();
    test_shift_and_wall();
    test_traction();
    test_redline_and_lights();
    puts("DualSense alternate effects and telemetry fallbacks passed.");
    return 0;
}
