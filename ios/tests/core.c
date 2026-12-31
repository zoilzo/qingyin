#include "../Core.h"
#include <assert.h>
#include <stdio.h>

int main(void) {
    int checks = 0;
#define CHECK(x) do { assert(x); ++checks; } while (0)
    for (int mode=0; mode<=3; mode++) {
        CHECK(qy_next(0,0,0,mode,0)==-1);
        CHECK(qy_next(3,-1,0,mode,0)==0);
        CHECK(qy_next(1,0,1,mode,0)==0);
        CHECK(qy_next(4,0,-1,mode,0)==3);
    }
    CHECK(qy_next(1,0,0,0,0)==-1);
    CHECK(qy_next(3,2,0,0,0)==-1);
    CHECK(qy_next(3,2,0,1,0)==0);
    CHECK(qy_next(3,1,0,2,0)==1);
    CHECK(qy_next(3,1,1,2,0)==2);
    CHECK(qy_next(1,0,0,3,0)==0);
    for (int n=2;n<32;n++) for(int i=0;i<n;i++) for(int r=0;r<n-1;r++) {
        int j=qy_next(n,i,0,3,(uint32_t)r);
        CHECK(j!=i && j>=0 && j<n);
    }
    CHECK(qy_bound(NAN,123)==0);
    CHECK(qy_bound(1,INFINITY)==0);
    CHECK(qy_bound(180,130)==130);
    CHECK(qy_bound(-1,100)==0);
    CHECK(qy_bound(0.125,20)==0.125);
    CHECK(qy_accept(2,2,1));
    CHECK(!qy_accept(1,2,1));
    CHECK(!qy_accept(2,2,0));
    CHECK(qy_after_delete(1,0,0)==-1);
    CHECK(qy_after_delete(4,3,1)==2);
    CHECK(qy_after_delete(4,3,3)==2);
    CHECK(qy_after_delete(4,1,1)==1);
    CHECK(qy_after_delete(4,1,2)==1);
    printf("PASS %d playback policy checks\n",checks);
    return 0;
}
