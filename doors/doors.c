/*
 * doors.c — a C stand-in for two door sensors on one bus, each with its own clock.
 *
 * There is no hardware in this sample. This program plays two sensors: the
 * loading-bay door (clock correct) and the office door (clock 5 s fast, a
 * board whose real-time clock was never set right). Each event carries the
 * sensor's own timestamp in milliseconds. A heartbeat every 0.5 s carries
 * each sensor's clock so the drift can be measured. "walk" on stdin plays one
 * person going through the office door and, 1 s later, the loading-bay door.
 *
 *   out: {"tick":true,"bay_ms":..., "office_ms":...}
 *        {"door":"office","event":"opened","device_ms":...}
 *
 * Build: cc -O2 -o doors doors.c
 */
#include <stdio.h>
#include <string.h>
#include <sys/select.h>
#include <sys/time.h>

static long long now_ms(void) {
    struct timeval tv;
    gettimeofday(&tv, NULL);
    return (long long)tv.tv_sec * 1000 + tv.tv_usec / 1000;
}

int main(void) {
    setvbuf(stdout, NULL, _IOLBF, 0);
    /* Unbuffered: a second command already sent must stay visible to select(). */
    setvbuf(stdin, NULL, _IONBF, 0);
    const long long office_skew = 5000; /* the office sensor's clock runs 5 s ahead */
    long long bay_due = 0, last_tick = 0;
    char line[32];
    for (;;) {
        fd_set fds;
        FD_ZERO(&fds);
        FD_SET(0, &fds);
        struct timeval tv = { 0, 50000 };
        if (select(1, &fds, NULL, NULL, &tv) > 0) {
            if (!fgets(line, sizeof line, stdin)) return 0;
            if (strncmp(line, "walk", 4) == 0) {
                printf("{\"door\":\"office\",\"event\":\"opened\",\"device_ms\":%lld}\n", now_ms() + office_skew);
                bay_due = now_ms() + 1000;
            }
        }
        if (bay_due && now_ms() >= bay_due) {
            printf("{\"door\":\"bay\",\"event\":\"opened\",\"device_ms\":%lld}\n", now_ms());
            bay_due = 0;
        }
        if (now_ms() - last_tick >= 500) {
            last_tick = now_ms();
            printf("{\"tick\":true,\"bay_ms\":%lld,\"office_ms\":%lld}\n", now_ms(), now_ms() + office_skew);
        }
    }
}
