/* PeriBar Q6 Max telemetry, GPL-2.0-or-later (QMK integration). */
#pragma once

#include "battery.h"
#include "raw_hid.h"
#include "keychron_raw_hid.h"
#include "wireless.h"
#include "transport.h"
#include "lpm.h"

// This experimental protocol uses only keyboard -> host vendor HID reports.
// It does not reset the idle timer or change any keyboard/radio sleep setting.
static uint32_t peribar_last_report;
static uint16_t peribar_sequence;

static void peribar_battery_report(bool force) {
    if (get_transport() != TRANSPORT_P2P4 || wireless_get_state() != WT_CONNECTED) return;
    if (!force && timer_elapsed32(peribar_last_report) < 5000) return;
    peribar_last_report = timer_read32();

    uint16_t mv = battery_get_voltage();
    uint8_t charge = 0;
    if (usb_power_connected()) {
#if defined(BAT_CHARGING_PIN)
        charge = gpio_read_pin(BAT_CHARGING_PIN) == BAT_CHARGING_LEVEL ? 1 : 2;
#else
        charge = 3;
#endif
    }
    uint8_t report[32] = {0};
    report[0] = 0xA4;
    report[1] = 'P';
    report[2] = 'B';
    report[3] = 1; // Protocol version
    report[4] = 6; // Q6 Max
    report[5] = (!battery_power_on_sample() && mv >= 2500 && mv <= 5000) ? 1 : 0;
    report[6] = battery_get_percentage();
    report[7] = mv & 0xFF;
    report[8] = mv >> 8;
    report[9] = charge;
    report[10] = peribar_sequence & 0xFF;
    report[11] = peribar_sequence >> 8;
    report[12] = TRANSPORT_P2P4;
    ++peribar_sequence;

    kc_raw_hid_send(RAW_HID_SRC_WIRELESS, report, sizeof(report));
    // Optional cable mirror while the mode switch remains on 2.4G. This helps
    // separate a firmware issue from receiver forwarding limitations.
    if (usb_power_connected()) kc_raw_hid_send(RAW_HID_SRC_USB, report, sizeof(report));
}

void housekeeping_task_user(void) {
    peribar_battery_report(false);
}
