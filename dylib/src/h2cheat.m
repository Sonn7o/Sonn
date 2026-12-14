// h2cheat.m —— Harekat 2 Online 注入式外挂（Unity 6000.3.3f1 / il2cpp / PUN2）
// 构建：xcrun -sdk iphoneos clang -arch arm64 -dynamiclib …（见 build.sh）
// 注入：LC_LOAD_DYLIB @executable_path/Frameworks/libh2cheat.dylib
//
// 原理：UnityFramework 导出了完整的 il2cpp C API，本 dylib 全部走 dlsym + il2cpp_runtime_invoke，
//       不改任何机器码、不打 inline hook —— 重签后即可用，绕开 iOS 的 __TEXT 只读限制。
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <dlfcn.h>
#import <math.h>
#import <string.h>
#import "il2cpp_api.h"
#import "h2config.h"
#import "overlay.h"

typedef struct { float x, y, z; } V3;
typedef struct { float x, y, z, w; } Q4;

#pragma pack(push, 1)
typedef struct { int key; int hidden; int fake; uint8_t active; uint8_t inited; } ObInt;      // 20B
typedef struct { int key; int hidden; uint8_t old[4]; float fake; uint8_t active; uint8_t inited; } ObFloat; // 22B
#pragma pack(pop)

// ObscuredFloat 解码/编码：value = bitcast(hidden ^ key)
static inline float i2f(int i) { float f; memcpy(&f, &i, 4); return f; }
static inline int f2i(float f) { int i; memcpy(&i, &f, 4); return i; }

static H2Il2Cpp A;
static void* g_unity = NULL;
static Il2CppDomain* g_dom = NULL;
static BOOL g_ready = NO;

static Il2CppClass *kPlayer, *kWeapon, *kRecoil, *kObject, *kCamera, *kTransform, *kComponent, *kScreen, *kQuat;
static MethodInfo *mFind, *mCamMain, *mW2S, *mGetPos, *mGetRot, *mSetRot, *mGetTransform, *mScreenW, *mScreenH;
static MethodInfo *mIsDead, *mTeam, *mHealth, *mMaxHealth, *mSetHealth, *mUsername, *mCurWeapon, *mNametag;
static MethodInfo *mGetAmmo, *mSetAmmo, *mCanReload, *mEuler, *mSlerp;
static FieldInfo *fRecoilAccum, *fRecoilKick, *fPw;

#define LOG(fmt, ...) NSLog(@"[h2] " fmt, ##__VA_ARGS__)

static inline Il2CppObject* inv(MethodInfo* m, void* self, void** args) {
    if (!m) return NULL;
    Il2CppException* e = NULL;
    return A.runtime_invoke(m, self, args, &e);
}
static inline void* objInv(MethodInfo* m, void* self) { return inv(m, self, NULL); }

static inline V3 unboxV3(Il2CppObject* boxed) {
    V3 v = {0, 0, 0};
    if (boxed) v = *(V3*)A.object_unbox(boxed);
    return v;
}
static inline Q4 unboxQ4(Il2CppObject* boxed) {
    Q4 q = {0, 0, 0, 1};
    if (boxed) q = *(Q4*)A.object_unbox(boxed);
    return q;
}

static V3 posOf(void* obj) {
    void* t = objInv(mGetTransform, obj);
    if (!t) return (V3){0, 0, 0};
    return unboxV3(objInv(mGetPos, t));
}

static int screenW(void) { return mScreenW ? (int)(intptr_t)objInv(mScreenW, NULL) : 1170; }
static int screenH(void) { return mScreenH ? (int)(intptr_t)objInv(mScreenH, NULL) : 2532; }

static BOOL w2s(void* cam, V3 world, V3* out) {
    if (!mW2S || !cam) return NO;
    V3 arg = world;
    void* args[1] = { &arg };
    Il2CppObject* boxed = inv(mW2S, cam, args);
    if (!boxed) return NO;
    V3 s = *(V3*)A.object_unbox(boxed);
    out->x = s.x;
    out->y = (float)screenH() - s.y;
    out->z = s.z;
    return YES;
}

static NSString* strOf(Il2CppString* s) {
    if (!s) return @"";
    int32_t n = s->length;
    if (n <= 0 || n > 64) return @"";
    return [NSString stringWithCharacters:s->chars length:n];
}

// ---------------------------------------------------------------- bootstrap

static int boot(void) {
    if (!g_unity) {
        NSString* fw = [NSBundle.mainBundle.privateFrameworksPath
            stringByAppendingPathComponent:@"UnityFramework.framework/UnityFramework"];
        g_unity = dlopen(fw.fileSystemRepresentation, RTLD_NOW | RTLD_NOLOAD);
        if (!g_unity) g_unity = dlopen(fw.fileSystemRepresentation, RTLD_NOW | RTLD_GLOBAL);
        if (!g_unity) return -1;
    }
    int rc = h2_il2cpp_load(g_unity, &A);
    if (rc) { LOG("dlsym fail line %d", rc); return -2; }

    g_dom = A.domain_get();
    if (!g_dom) return -3;
    A.thread_attach(g_dom);

    const Il2CppAssembly* asm_ = A.domain_assembly_open(g_dom, "Assembly-CSharp");
    if (!asm_) { LOG("Assembly-CSharp not found"); return -4; }
    const Il2CppImage* img = A.assembly_get_image(asm_);

    kPlayer    = A.class_from_name(img, "Devlaps.H2.GameCore.H2Player", "H2PlayerBehaviour");
    kWeapon    = A.class_from_name(img, "Devlaps.H2.GameCore.Weapon", "H2Weapon");
    kRecoil    = A.class_from_name(img, "", "BarrelRecoil");
    if (!kPlayer) { LOG("H2PlayerBehaviour not found"); return -5; }
    if (!kWeapon) LOG("H2Weapon not found");

    const Il2CppAssembly* ua = A.domain_assembly_open(g_dom, "UnityEngine.CoreModule");
    const Il2CppImage* ui = ua ? A.assembly_get_image(ua) : NULL;
    if (ui) {
        kObject    = A.class_from_name(ui, "UnityEngine", "Object");
        kCamera    = A.class_from_name(ui, "UnityEngine", "Camera");
        kTransform = A.class_from_name(ui, "UnityEngine", "Transform");
        kComponent = A.class_from_name(ui, "UnityEngine", "Component");
        kScreen    = A.class_from_name(ui, "UnityEngine", "Screen");
        kQuat      = A.class_from_name(ui, "UnityEngine", "Quaternion");
        mFind          = A.class_get_method_from_name(kObject, "FindObjectsOfType", 1);
        mCamMain       = A.class_get_method_from_name(kCamera, "get_main", 0);
        mW2S           = A.class_get_method_from_name(kCamera, "WorldToScreenPoint", 1);
        mGetTransform  = A.class_get_method_from_name(kComponent, "get_transform", 0);
        mGetPos        = A.class_get_method_from_name(kTransform, "get_position", 0);
        mGetRot        = A.class_get_method_from_name(kTransform, "get_rotation", 0);
        mSetRot        = A.class_get_method_from_name(kTransform, "set_rotation", 1);
        mScreenW       = A.class_get_method_from_name(kScreen, "get_width", 0);
        mScreenH       = A.class_get_method_from_name(kScreen, "get_height", 0);
        mEuler         = A.class_get_method_from_name(kQuat, "Euler", 1);
        mSlerp         = A.class_get_method_from_name(kQuat, "Slerp", 3);
    }

    mIsDead     = A.class_get_method_from_name(kPlayer, "get_IsDead", 0);
    mTeam       = A.class_get_method_from_name(kPlayer, "get_TeamCode", 0);
    mHealth     = A.class_get_method_from_name(kPlayer, "get_Health", 0);
    mMaxHealth  = A.class_get_method_from_name(kPlayer, "get_MaxHealth", 0);
    mSetHealth  = A.class_get_method_from_name(kPlayer, "set_Health", 1);
    mUsername   = A.class_get_method_from_name(kPlayer, "get_Username", 0);
    mCurWeapon  = A.class_get_method_from_name(kPlayer, "get_CurrentWeapon", 0);
    mNametag    = A.class_get_method_from_name(kPlayer, "get_GetNametagPosition", 0);
    fPw         = A.class_get_field_from_name(kPlayer, "pw");
    if (kWeapon) {
        mGetAmmo   = A.class_get_method_from_name(kWeapon, "get_CurrentAmmo", 0);
        mSetAmmo   = A.class_get_method_from_name(kWeapon, "set_CurrentAmmo", 1);
        mCanReload = A.class_get_method_from_name(kWeapon, "get_CanReload", 0);
    }
    if (kRecoil) {
        fRecoilAccum = A.class_get_field_from_name(kRecoil, "recoilAccumulation");
        fRecoilKick  = A.class_get_field_from_name(kRecoil, "verticalKickAmount");
    }

    LOG("boot ok  player=%p weapon=%p recoil=%p find=%p w2s=%p", kPlayer, kWeapon, kRecoil, mFind, mW2S);
    return 0;
}

// ---------------------------------------------------------------- 数值操作

static BOOL isLocal(void* player) {
    if (!fPw) return NO;
    void* pv = NULL;
    A.field_get_value(player, fPw, &pv);
    if (!pv) return NO;
    Il2CppClass* k = A.object_get_class(pv);
    static Il2CppClass* cachedK = NULL;
    static MethodInfo* cachedM = NULL;
    if (k != cachedK) {
        cachedK = k;
        cachedM = A.class_get_method_from_name(k, "get_IsMine", 0);
    }
    if (!cachedM) return NO;
    return (BOOL)(intptr_t)objInv(cachedM, pv);
}

static void lockHealth(void* player) {
    if (!mMaxHealth || !mSetHealth) return;
    Il2CppObject* bx = inv(mMaxHealth, player, NULL);
    Il2CppObject* bc = inv(mHealth, player, NULL);
    if (!bx || !bc) return;
    ObFloat* mx = (ObFloat*)A.object_unbox(bx);
    ObFloat* cu = (ObFloat*)A.object_unbox(bc);
    float v = i2f(mx->hidden ^ mx->key);
    if (v <= 0) return;
    cu->hidden = f2i(v) ^ cu->key;
    cu->fake = v;
    cu->active = 1;
    cu->inited = 1;
    void* args[1] = { cu };
    inv(mSetHealth, player, args);
}

static void refillAmmo(void* player) {
    if (!mCurWeapon || !mGetAmmo || !mSetAmmo) return;
    void* w = objInv(mCurWeapon, player);
    if (!w) return;
    Il2CppObject* bx = inv(mGetAmmo, w, NULL);
    if (!bx) return;
    ObInt* r = (ObInt*)A.object_unbox(bx);
    int v = r->hidden ^ r->key;
    if (v >= 900) return;
    r->hidden = 999 ^ r->key;
    r->fake = 999;
    r->active = 1;
    r->inited = 1;
    void* args[1] = { r };
    inv(mSetAmmo, w, args);
}

static void zeroRecoil(void) {
    if (!kRecoil || !fRecoilAccum || !mFind) return;
    void* args[1] = { A.type_get_object(A.class_get_type(kRecoil)) };
    Il2CppObject* arr = inv(mFind, NULL, args);
    if (!arr) return;
    int n = A.array_length((Il2CppArray*)arr);
    uint8_t* data = (uint8_t*)arr + 0x20;
    float zero = 0;
    for (int i = 0; i < n && i < 64; i++) {
        void* o = *(void**)(data + 8 * i);
        if (!o) continue;
        A.field_set_value(o, fRecoilAccum, &zero);
        if (fRecoilKick) A.field_set_value(o, fRecoilKick, &zero);
    }
}

// ---------------------------------------------------------------- 自瞄

static void aimAt(void* cam, V3 target) {
    if (!mEuler || !mSetRot || !mGetRot) return;
    V3 cp = posOf(cam);
    float dx = target.x - cp.x, dy = target.y - cp.y, dz = target.z - cp.z;
    if (fabsf(dx) + fabsf(dy) + fabsf(dz) < 0.01f) return;
    float yaw = atan2f(dx, dz) * 180.0f / (float)M_PI;
    float pitch = -atan2f(dy, sqrtf(dx * dx + dz * dz)) * 180.0f / (float)M_PI;

    V3 e = { pitch, yaw, 0 };
    void* ea[1] = { &e };
    Il2CppObject* qb = inv(mEuler, NULL, ea);
    if (!qb) return;

    void* t = objInv(mGetTransform, cam);
    if (!t) return;
    Il2CppObject* cur = inv(mGetRot, t, NULL);
    if (!cur) return;

    void* sa[3];
    float sm = g_aimSmooth;
    sa[0] = A.object_unbox(cur);
    sa[1] = A.object_unbox(qb);
    sa[2] = &sm;
    Il2CppObject* q2 = inv(mSlerp, NULL, sa);
    if (!q2) return;
    void* args[1] = { A.object_unbox(q2) };
    inv(mSetRot, t, args);
}

// ---------------------------------------------------------------- 主循环

static void* g_players[256];
static int g_playerCount = 0;
static int g_frame = 0;

static void refreshPlayers(void) {
    g_playerCount = 0;
    if (!mFind || !kPlayer) return;
    void* args[1] = { A.type_get_object(A.class_get_type(kPlayer)) };
    Il2CppObject* arr = inv(mFind, NULL, args);
    if (!arr) return;
    int n = A.array_length((Il2CppArray*)arr);
    uint8_t* data = (uint8_t*)arr + 0x20;
    for (int i = 0; i < n && i < 256; i++) {
        void* o = *(void**)(data + 8 * i);
        if (o) g_players[g_playerCount++] = o;
    }
}

static void tick(CADisplayLink* link) {
    if (!g_ready) return;
    g_frame++;

    if ((g_frame & 15) == 0) refreshPlayers();

    void* cam = objInv(mCamMain, NULL);
    void* me = NULL;
    for (int i = 0; i < g_playerCount; i++) {
        if (isLocal(g_players[i])) { me = g_players[i]; break; }
    }

    if (g_god && me) lockHealth(me);
    if (g_infammo && me) refillAmmo(me);
    if (g_norecoil && (g_frame & 3) == 0) zeroRecoil();   // 后座清零不需要每帧，节流避免 FindObjectsOfType 太贵

    if (g_esp && cam) {
        NSMutableArray* entries = [NSMutableArray array];
        V3 cp = posOf(cam);
        int myTeam = me && mTeam ? (int)(intptr_t)objInv(mTeam, me) : -1;

        for (int i = 0; i < g_playerCount; i++) {
            void* p = g_players[i];
            if (p == me) continue;
            if (mIsDead && (intptr_t)objInv(mIsDead, p)) continue;
            int team = mTeam ? (int)(intptr_t)objInv(mTeam, p) : -1;
            if (myTeam >= 0 && team == myTeam) continue;

            V3 wp = posOf(p);
            float dist = sqrtf(powf(wp.x - cp.x, 2) + powf(wp.y - cp.y, 2) + powf(wp.z - cp.z, 2));
            if (dist > g_espDist) continue;

            V3 sp;
            if (!w2s(cam, wp, &sp) || sp.z <= 0) continue;
            if (sp.x < 0 || sp.y < 0 || sp.x > screenW() || sp.y > screenH()) continue;

            float h = fmaxf(26.0f, 9000.0f / fmaxf(dist, 1.0f));
            float w = h * 0.42f;

            NSString* name = @"";
            if (mUsername) {
                Il2CppString* s = (Il2CppString*)objInv(mUsername, p);
                name = strOf(s);
            }
            float hp = 0, mx = 0;
            if (mHealth && mMaxHealth) {
                Il2CppObject* b1 = inv(mHealth, p, NULL);
                Il2CppObject* b2 = inv(mMaxHealth, p, NULL);
                if (b1) { ObFloat* o = (ObFloat*)A.object_unbox(b1); hp = i2f(o->hidden ^ o->key); }
                if (b2) { ObFloat* o = (ObFloat*)A.object_unbox(b2); mx = i2f(o->hidden ^ o->key); }
            }

            [entries addObject:@{
                @"x": @(sp.x), @"y": @(sp.y), @"w": @(w), @"h": @(h),
                @"text": [NSString stringWithFormat:@"%@  %.0f/%.0f  %.0fm", name, hp, mx, dist],
                @"color": team == 0 ? UIColor.greenColor : UIColor.redColor,
            }];
        }
        [H2OverlayView.shared updateWithEntries:entries];
    } else if (!g_esp) {
        [H2OverlayView.shared clear];
    }

    if (g_aim && cam) {
        float cx = screenW() / 2.0f, cy = screenH() / 2.0f;
        float best = g_aimFov;
        void* target = NULL;
        for (int i = 0; i < g_playerCount; i++) {
            void* p = g_players[i];
            if (p == me) continue;
            if (mIsDead && (intptr_t)objInv(mIsDead, p)) continue;
            V3 sp;
            V3 wp = mNametag ? unboxV3(objInv(mNametag, p)) : posOf(p);
            if (!w2s(cam, wp, &sp) || sp.z <= 0) continue;
            float d = hypotf(sp.x - cx, sp.y - cy);
            if (d < best) { best = d; target = p; }
        }
        if (target) {
            V3 aimPoint = mNametag ? unboxV3(objInv(mNametag, target)) : posOf(target);
            aimAt(cam, aimPoint);
        }
    }
}

// ---------------------------------------------------------------- 入口

@interface H2Ticker : NSObject
- (void)tick:(CADisplayLink*)link;
@end

@implementation H2Ticker
- (void)tick:(CADisplayLink*)link { tick(link); }
@end

static void start(void) {
    if (g_ready) return;
    static int tries = 0;
    if (boot() != 0) {
        if (++tries > 150) { LOG("boot 放弃（30s 内没拿到 il2cpp），检查类名/UnityFramework 是否已加载"); return; }
        // Unity 还没起来，200ms 后重试
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ start(); });
        return;
    }
    g_ready = YES;
    [H2OverlayView.shared attach];
    [H2MenuView.shared attach];

    static H2Ticker* ticker = nil;
    static CADisplayLink* link = nil;
    if (!ticker) ticker = [H2Ticker new];
    if (!link) {
        link = [CADisplayLink displayLinkWithTarget:ticker selector:@selector(tick:)];
        link.preferredFramesPerSecond = 60;
        [link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    }
    LOG("cheat running");
}

__attribute__((constructor)) static void h2_init(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        // 等 app 起来、Unity 加载完
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ start(); });
    });
}
