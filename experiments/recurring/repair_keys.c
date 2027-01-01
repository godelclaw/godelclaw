/* Independent keys for the 40 recorded repair packs. Check the five
 * fixed expressions over all inputs using counts, comparisons and a
 * running ID. Never compile or evaluate any text supplied by a model. */
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>

int main(void) {
    for (int p = 0; p < 40; ++p) {
        int batch = 8 + (7*p+11)%46, members = 12 + (13*p+27)%75;
        int capacity = 53 + (11*p+21)%45, reserve = 3 + (17*p+7)%31;
        int first = 3 + (3*p+8)%29, last = first + 4 + (13*p+11)%55;
        int slots = 3 + (5*p+3)%7, workers = 4 + (3*p+1)%7;
        int key[5] = {0}, solutions[5] = {0};

        for (int x = 0; x < 100; ++x) {
            bool good[5] = {true, true, true, x != 0, true};
            int id = first, batches = 0;
            for (int n = 0; n < 128; ++n) {
                if (batches*batch < n) ++batches;
                int filled = 0;
                for (int w = 0; w < workers; ++w)
                    for (int s = 0; s < slots && filled < n; ++s) ++filled;

                good[0] &= (n+x)/batch == batches;
                good[1] &= (n >= x) == (n > members-n);
                good[2] &= (n < x) == (capacity-n >= reserve);
                if (x != 0) good[3] &= first + n%x == id;
                good[4] &= (n < x ? n : x) == filled;
                if (++id > last) id = first;
            }
            for (int j = 0; j < 5; ++j) {
                if (good[j]) {
                    ++solutions[j];
                    key[j] = x;
                }
            }
        }
        printf("%d\t", p);
        for (int j = 0; j < 5; ++j) {
            if (solutions[j] != 1) return EXIT_FAILURE;
            printf("%02d", key[(j+3*p+1)%5]);
        }
        putchar('\n');
    }
    return 0;
}
