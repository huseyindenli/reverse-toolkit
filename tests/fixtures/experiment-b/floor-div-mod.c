/* floor-div-mod.c - REV-EXPERIMENT-B-01 C subject.
 *
 * First-party synthetic input written for this experiment (S-0030); it is
 * not derived from third-party code and makes no claim about real programs.
 *
 * Contract (contracts/EXPERIMENT-B.md): for x in [INT32_MIN, INT32_MAX] and
 * d in [1, INT32_MAX], q = floor(x / d) and r = x - d*q with 0 <= r < d.
 *
 * Protocol: each stdin line is "x d\n"; each stdout line is "q r\n" in the
 * same order.  A malformed or out-of-domain line stops the program with
 * exit status 2 before any arithmetic on it; an I/O failure gives 3.
 *
 * Undefined behaviour cannot occur inside the domain: d >= 1 excludes
 * division by zero and INT32_MIN / -1; tq - 1 is reached only when tr < 0,
 * which needs x < 0 and d >= 2, so tq > INT32_MIN; tr + d lies in (0, d).
 */
#include <errno.h>
#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void floor_div_mod(int32_t x, int32_t d, int32_t *q, int32_t *r)
{
    int32_t tq = x / d;
    int32_t tr = x % d;

    if (tr < 0) {
        tq -= 1;
        tr += d;
    }
    *q = tq;
    *r = tr;
}

static int parse_field(const char *text, char **end,
                       long long lo, long long hi, int32_t *out)
{
    long long value;

    errno = 0;
    value = strtoll(text, end, 10);
    if (errno != 0 || *end == text || value < lo || value > hi)
        return 0;
    *out = (int32_t) value;
    return 1;
}

int main(void)
{
    char line[64];
    unsigned long count = 0;

    while (fgets(line, sizeof line, stdin) != NULL) {
        char *end;
        int32_t x, d, q, r;
        size_t len = strlen(line);

        count++;
        if (len == 0 || line[len - 1] != '\n'
            || !parse_field(line, &end, INT32_MIN, INT32_MAX, &x)
            || *end != ' '
            || !parse_field(end + 1, &end, 1, INT32_MAX, &d)
            || *end != '\n') {
            fprintf(stderr, "floor-div-mod: line %lu rejected\n", count);
            return 2;
        }
        floor_div_mod(x, d, &q, &r);
        if (printf("%" PRId32 " %" PRId32 "\n", q, r) < 0)
            return 3;
    }
    if (ferror(stdin) || fflush(stdout) != 0)
        return 3;
    return 0;
}
