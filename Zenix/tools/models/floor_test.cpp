#include <algorithm>
#include <cmath>
#include <cstdio>
struct Deck { float y0, y1, half, z; const char* name; };
constexpr Deck kDecks[] = {{-36.f, -20.f, 5.9f, 0.9f, "Beach club"}, {-24.f, 31.f, 6.1f, 3.4f, "Main deck"}, {-19.f, 9.f, 5.7f, 6.4f, "Upper deck"},
                           {-14.f, 5.f, 5.5f, 9.4f, "Bridge deck"}, {-4.5f, 1.5f, 4.2f, 12.2f, "Sun deck"}};
constexpr float kLanding[5] = {3.3f, 5.35f, -4.55f, -3.3f, 12.2f};  // x0, x1, y0, y1, z: the top of the sun deck's stairs
struct Ramp { float y0, y1, x, z0, z1; };
constexpr Ramp kRamps[] = {{-29.f, -24.f, 4.9f, 0.9f, 3.4f}, {-29.f, -24.f, -4.9f, 0.9f, 3.4f}, {-24.f, -19.f, 3.9f, 3.4f, 6.4f},
                           {-19.f, -14.f, -3.7f, 6.4f, 9.4f}, {-9.1f, -4.5f, 4.7f, 9.4f, 12.2f}};
constexpr float kPool[4] = {-2.6f, 2.6f, -34.f, -28.f};
struct Pad { float x, y, r, z; };
constexpr Pad kPads[] = {{0.f, 21.f, 5.2f, 3.4f}, {-1.f, -9.4f, 3.9f, 9.4f}};
constexpr float kFootAbove = 1.0f;  // a ped's origin above its feet

float hullHalf(float y) {
    if (y >= 37.f) return 0.f;
    const float t = std::max(0.f, (y - 4.f) / 33.f);
    return 6.35f * std::pow(1.f - std::pow(t, 2.3f), 0.9f) * (1.f - 0.06f * std::max(0.f, (-20.f - y) / 16.f)) - 0.15f;
}

// The walkable height at (x, y): the highest surface at or below `feet` + a step. False: open air, or the pool.
bool floorAt(float x, float y, float feet, float* out) {
    float best = -100.f;
    for (const Ramp& r : kRamps)
        if (std::fabs(x - r.x) <= 0.65f && y >= r.y0 && y <= r.y1) {
            const float z = r.z0 + (r.z1 - r.z0) * (y - r.y0) / (r.y1 - r.y0);
            if (z <= feet + 0.75f) best = std::max(best, z);
        }
    if (x > kLanding[0] && x < kLanding[1] && y > kLanding[2] && y < kLanding[3] && kLanding[4] <= feet + 0.75f) best = std::max(best, kLanding[4]);
    for (int i = 0; i < 5; ++i) {
        const Deck& d = kDecks[i];
        if (y < d.y0 || y > d.y1 || d.z > feet + 0.75f) continue;
        if (std::fabs(x) > (i < 2 ? std::min(d.half, hullHalf(y)) : d.half)) continue;
        if (i == 0 && x > kPool[0] && x < kPool[1] && y > kPool[2] && y < kPool[3]) continue;
        best = std::max(best, d.z);
    }
    *out = best;
    return best > -99.f;
}


int main(){ int bad=0; auto walk=[&](const char*n,float x0,float y0,float x1,float y1,float feet,float want){ float z=feet; for(int i=0;i<=400;++i){ float t=i/400.f,x=x0+(x1-x0)*t,y=y0+(y1-y0)*t,f; if(!floorAt(x,y,z,&f)){ printf("%s: hole at %.2f %.2f\n",n,x,y); ++bad; return; } if(std::fabs(f-z)>.3f){ printf("%s: jump %.2f->%.2f at %.2f %.2f\n",n,z,f,x,y); ++bad; return;} z=f; } bool ok=std::fabs(z-want)<.05f; bad+=!ok; printf("%s: arrives %.2f (%s)\n",n,z,ok?"ok":"BAD"); };
 walk("beach club > main, right stair",4.9f,-31,4.9f,-22,.9f,3.4f); walk("beach club > main, left stair",-4.9f,-31,-4.9f,-22,.9f,3.4f);
 walk("main > upper",3.9f,-24,3.9f,-18,3.4f,6.4f); walk("upper > bridge",-3.7f,-19,-3.7f,-13,6.4f,9.4f); walk("bridge > sun",4.7f,-9.1f,4.7f,-4.f,9.4f,12.2f); walk("landing > bar",4.7f,-4.f,1.f,-3.6f,12.2f,12.2f);
 walk("sun > bridge down",4.7f,-4.f,4.7f,-9.f,12.2f,9.4f); walk("lounge, aft to bow pad",0,-20,0,21,3.4f,3.4f); walk("under the upper deck stays on main",0,-22,0,8,3.4f,3.4f); walk("to the helm",-3,-10,0,1,9.4f,9.4f);
 float f; bool p=floorAt(0,-31,.9f,&f); printf("pool is open: %s\n",p?"BAD":"ok"); bad+=p; bool o=floorAt(9,0,3.4f,&f); printf("overboard is open: %s\n",o?"BAD":"ok"); bad+=o; bool fall=floorAt(5.6f,-2,9.f,&f)&&std::fabs(f-6.4f)<.01f; printf("a fall from the bridge rail lands on the upper deck: %s\n",fall?"ok":"BAD"); bad+=!fall; printf("%d problem(s)\n",bad); return bad; }
