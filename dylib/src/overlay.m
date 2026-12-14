// overlay.m —— ESP 覆盖层 + 功能菜单（纯 UIKit，叠在 Unity 视图之上）
#import "overlay.h"
#import "h2config.h"
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>

@interface H2MenuView ()
- (BOOL)valueFor:(NSString*)key;
- (void)switchChanged:(UISwitch*)sw;
- (void)toggle;
@end

volatile int   g_esp = 1;
volatile int   g_aim = 0;
volatile int   g_god = 0;
volatile int   g_norecoil = 1;
volatile int   g_infammo = 1;
volatile int   g_dmgx = 0;
volatile float g_aimFov = 220.0f;
volatile float g_aimSmooth = 0.35f;
volatile float g_espDist = 400.0f;

static UIWindow* h2_keyWindow(void) {
    for (UIScene* sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow* w in ((UIWindowScene*)sc).windows) {
            if (w.isKeyWindow) return w;
        }
    }
    return UIApplication.sharedApplication.windows.firstObject;
}

#pragma mark - ESP 层

@implementation H2OverlayView {
    CAShapeLayer* _boxes;
    NSMutableArray<UILabel*>* _labels;
}

+ (instancetype)shared {
    static H2OverlayView* inst;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [H2OverlayView new]; });
    return inst;
}

- (instancetype)init {
    if ((self = [super init])) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = UIColor.clearColor;
        _boxes = [CAShapeLayer layer];
        _boxes.strokeColor = UIColor.greenColor.CGColor;
        _boxes.fillColor = UIColor.clearColor.CGColor;
        _boxes.lineWidth = 1.2;
        [self.layer addSublayer:_boxes];
        _labels = [NSMutableArray array];
    }
    return self;
}

- (void)attach {
    UIWindow* w = h2_keyWindow();
    if (!w) return;
    if (self.superview == w) return;
    self.frame = w.bounds;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [w addSubview:self];
    [w bringSubviewToFront:self];
}

- (UILabel*)labelAt:(NSUInteger)i {
    while (_labels.count <= i) {
        UILabel* l = [UILabel new];
        l.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightBold];
        l.textColor = UIColor.greenColor;
        l.backgroundColor = [UIColor colorWithWhite:0 alpha:0.35];
        l.numberOfLines = 1;
        [_labels addObject:l];
        [self addSubview:l];
    }
    return _labels[i];
}

- (void)updateWithEntries:(NSArray<NSDictionary*>*)entries {
    [self attach];
    UIBezierPath* path = [UIBezierPath bezierPath];
    NSUInteger li = 0;
    for (NSDictionary* e in entries) {
        CGFloat x = [e[@"x"] doubleValue], y = [e[@"y"] doubleValue];
        CGFloat w = [e[@"w"] doubleValue], h = [e[@"h"] doubleValue];
        [path appendPath:[UIBezierPath bezierPathWithRect:CGRectMake(x - w / 2, y - h, w, h)]];
        NSString* text = e[@"text"];
        if (text.length) {
            UILabel* l = [self labelAt:li++];
            l.hidden = NO;
            l.text = text;
            l.textColor = e[@"color"] ?: UIColor.greenColor;
            [l sizeToFit];
            l.center = CGPointMake(x, y - h - 12);
        }
    }
    _boxes.path = path.CGPath;
    for (NSUInteger i = li; i < _labels.count; i++) _labels[i].hidden = YES;
}

- (void)clear {
    _boxes.path = nil;
    for (UILabel* l in _labels) l.hidden = YES;
}

@end

#pragma mark - 菜单

@implementation H2MenuView {
    UIButton* _btn;
    UIView* _panel;
    BOOL _open;
}

+ (instancetype)shared {
    static H2MenuView* inst;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [H2MenuView new]; });
    return inst;
}

- (instancetype)init {
    if ((self = [super initWithFrame:CGRectMake(12, 80, 200, 44)])) {
        self.backgroundColor = UIColor.clearColor;
        _btn = [UIButton buttonWithType:UIButtonTypeSystem];
        _btn.frame = CGRectMake(0, 0, 44, 44);
        _btn.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
        _btn.layer.cornerRadius = 10;
        [_btn setTitle:@"H2" forState:UIControlStateNormal];
        [_btn setTitleColor:UIColor.greenColor forState:UIControlStateNormal];
        [_btn addTarget:self action:@selector(toggle) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_btn];

        _panel = [[UIView alloc] initWithFrame:CGRectMake(52, 0, 150, 250)];
        _panel.backgroundColor = [UIColor colorWithWhite:0 alpha:0.7];
        _panel.layer.cornerRadius = 10;
        _panel.hidden = YES;
        [self addSubview:_panel];

        NSArray* rows = @[
            @[@"ESP 透视", @"esp"],
            @[@"自瞄", @"aim"],
            @[@"无敌", @"god"],
            @[@"无后座", @"recoil"],
            @[@"无限弹药", @"ammo"],
            @[@"伤害x3", @"dmg"],
        ];
        CGFloat y = 8;
        for (NSArray* r in rows) {
            UILabel* lb = [[UILabel alloc] initWithFrame:CGRectMake(10, y + 6, 90, 28)];
            lb.text = r[0];
            lb.textColor = UIColor.whiteColor;
            lb.font = [UIFont systemFontOfSize:13];
            [_panel addSubview:lb];

            UISwitch* sw = [[UISwitch alloc] initWithFrame:CGRectMake(104, y, 44, 28)];
            sw.transform = CGAffineTransformMakeScale(0.75, 0.75);
            sw.tag = 1000 + [_panel.subviews count];
            sw.on = [self valueFor:r[1]];
            objc_setAssociatedObject(sw, @selector(toggle), r[1], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [sw addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
            [_panel addSubview:sw];
            y += 38;
        }
        _panel.frame = CGRectMake(52, 0, 150, y + 8);
        self.frame = CGRectMake(12, 80, 210, y + 10);
    }
    return self;
}

- (BOOL)valueFor:(NSString*)key {
    if ([key isEqualToString:@"esp"]) return g_esp;
    if ([key isEqualToString:@"aim"]) return g_aim;
    if ([key isEqualToString:@"god"]) return g_god;
    if ([key isEqualToString:@"recoil"]) return g_norecoil;
    if ([key isEqualToString:@"ammo"]) return g_infammo;
    if ([key isEqualToString:@"dmg"]) return g_dmgx;
    return NO;
}

- (void)switchChanged:(UISwitch*)sw {
    NSString* key = objc_getAssociatedObject(sw, @selector(toggle));
    int v = sw.isOn ? 1 : 0;
    if ([key isEqualToString:@"esp"]) g_esp = v;
    else if ([key isEqualToString:@"aim"]) g_aim = v;
    else if ([key isEqualToString:@"god"]) g_god = v;
    else if ([key isEqualToString:@"recoil"]) g_norecoil = v;
    else if ([key isEqualToString:@"ammo"]) g_infammo = v;
    else if ([key isEqualToString:@"dmg"]) g_dmgx = v;
}

- (void)toggle {
    _open = !_open;
    _panel.hidden = !_open;
    [h2_keyWindow() bringSubviewToFront:self];
}

- (void)attach {
    UIWindow* w = h2_keyWindow();
    if (!w) return;
    if (self.superview != w) {
        [w addSubview:self];
    }
    [w bringSubviewToFront:self];
}

@end
