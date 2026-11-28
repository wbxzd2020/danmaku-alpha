// DanmakuAlpha —— 给 iBox (com.super.tvbox) 增加"弹幕透明度"调节
//
// 设计思路（无源码条件下的最小侵入做法）：
//   1. 不 hook 任何私有类、不 hook Swift 符号，避免版本升级后崩。
//   2. 弹幕全部画在 XBarrageRenderer.framework 的 BarrageCanvas 这个 UIView 里，
//      而 BarrageCanvas 的 alpha 是独立的一层 —— 改它就等于整体调淡弹幕。
//   3. 主线程每 0.6s 扫一次视图树（只在 App 前台时扫），找到 canvas 就把 alpha
//      设成用户保存的值。用轮询而不是 hook，是因为注入时机、类加载顺序都不可控，
//      轮询是唯一不会踩时机坑的做法，代价是几十微秒。
//   4. 如果 canvas.alpha 已经是 0（App 自己在"关闭弹幕"），不去抢 —— 尊重开关。

#import <UIKit/UIKit.h>
#import <math.h>

static NSString *const kAlphaKey    = @"DMK_Alpha";
static NSString *const kButtonXKey  = @"DMK_BtnX";
static NSString *const kButtonYKey  = @"DMK_BtnY";

static const CGFloat kMinAlpha    = 0.10f;
static const CGFloat kMaxAlpha    = 1.00f;
static const CGFloat kButtonSide  = 36.0f;
static const CGFloat kPanelWidth  = 320.0f;
static const CGFloat kPanelHeight = 174.0f;

#pragma mark - 设置面板

@interface DMKPanel : UIView
@property (nonatomic, copy) void (^onChange)(CGFloat alpha);
@property (nonatomic, copy) void (^onClose)(void);
- (void)setValue:(CGFloat)value;
@end

@implementation DMKPanel {
    UILabel  *_title;
    UILabel  *_pct;
    UISlider *_slider;
    UIButton *_done;
    NSArray<UIButton *> *_presets;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor colorWithWhite:0.11 alpha:0.97];
        self.layer.cornerRadius = 16.0;
        self.layer.masksToBounds = YES;

        _title = [UILabel new];
        _title.text = @"弹幕透明度";
        _title.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
        _title.textColor = [UIColor whiteColor];
        [self addSubview:_title];

        _pct = [UILabel new];
        _pct.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightRegular];
        _pct.textColor = [UIColor colorWithWhite:0.65 alpha:1.0];
        _pct.textAlignment = NSTextAlignmentRight;
        [self addSubview:_pct];

        _slider = [UISlider new];
        _slider.minimumValue = kMinAlpha;
        _slider.maximumValue = kMaxAlpha;
        _slider.continuous = YES;
        [_slider addTarget:self action:@selector(_sliderMoved) forControlEvents:UIControlEventValueChanged];
        [self addSubview:_slider];

        NSArray *titles = @[@"100%", @"60%", @"30%"];
        NSMutableArray *arr = [NSMutableArray arrayWithCapacity:titles.count];
        for (NSInteger i = 0; i < (NSInteger)titles.count; i++) {
            UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
            [b setTitle:titles[i] forState:UIControlStateNormal];
            [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
            b.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
            b.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
            b.layer.cornerRadius = 8.0;
            b.tag = i;
            [b addTarget:self action:@selector(_presetTapped:) forControlEvents:UIControlEventTouchUpInside];
            [self addSubview:b];
            [arr addObject:b];
        }
        _presets = arr.copy;

        _done = [UIButton buttonWithType:UIButtonTypeSystem];
        [_done setTitle:@"完成" forState:UIControlStateNormal];
        [_done setTitleColor:[UIColor colorWithWhite:0.85 alpha:1.0] forState:UIControlStateNormal];
        _done.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
        _done.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.08];
        _done.layer.cornerRadius = 9.0;
        [_done addTarget:self action:@selector(_doneTapped) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_done];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    _title.frame  = CGRectMake(18.0, 16.0, w - 110.0, 20.0);
    _pct.frame    = CGRectMake(w - 92.0, 16.0, 74.0, 20.0);
    _slider.frame = CGRectMake(16.0, 44.0, w - 32.0, 30.0);

    CGFloat gap = 8.0;
    CGFloat bw  = (w - 36.0 - gap * 2.0) / 3.0;
    for (NSInteger i = 0; i < (NSInteger)_presets.count; i++) {
        _presets[i].frame = CGRectMake(18.0 + i * (bw + gap), 84.0, bw, 32.0);
    }
    _done.frame = CGRectMake(18.0, 126.0, w - 36.0, 34.0);
}

- (void)setValue:(CGFloat)value {
    _slider.value = value;
    [self _refreshPct];
}

- (void)_refreshPct {
    _pct.text = [NSString stringWithFormat:@"%ld%%", (long)lroundf(_slider.value * 100.0f)];
}

- (void)_sliderMoved {
    [self _refreshPct];
    if (self.onChange) self.onChange(_slider.value);
}

- (void)_presetTapped:(UIButton *)sender {
    CGFloat vals[3] = { 1.0f, 0.6f, 0.3f };
    NSInteger idx = sender.tag;
    if (idx < 0 || idx > 2) idx = 0;
    _slider.value = vals[idx];
    [self _sliderMoved];
}

- (void)_doneTapped {
    if (self.onClose) self.onClose();
}

@end

#pragma mark - 控制器

@interface DMKController : NSObject
@property (nonatomic, assign) CGFloat danmakuAlpha;
+ (instancetype)shared;
- (void)start;
@end

@implementation DMKController {
    NSTimer *_timer;
    UIButton *_button;
    UIView   *_panelHost;
}

+ (instancetype)shared {
    static DMKController *instance = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ instance = [DMKController new]; });
    return instance;
}

- (void)start {
    if (_timer) return;
    _danmakuAlpha = [self loadAlpha];
    __weak typeof(self) weakSelf = self;
    _timer = [NSTimer timerWithTimeInterval:0.6 repeats:YES block:^(NSTimer *t) {
        [weakSelf tick];
    }];
    [[NSRunLoop mainRunLoop] addTimer:_timer forMode:NSRunLoopCommonModes];
}

#pragma mark 存取

- (CGFloat)loadAlpha {
    NSNumber *n = [[NSUserDefaults standardUserDefaults] objectForKey:kAlphaKey];
    if (!n) return kMaxAlpha;
    CGFloat v = n.doubleValue;
    return MAX(kMinAlpha, MIN(kMaxAlpha, v));
}

- (void)applyAlpha:(CGFloat)alpha {
    alpha = MAX(kMinAlpha, MIN(kMaxAlpha, alpha));
    _danmakuAlpha = alpha;
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setDouble:alpha forKey:kAlphaKey];
    [d synchronize];
    [self applyNow];
}

#pragma mark 主循环

- (void)tick {
    UIApplication *app = [UIApplication sharedApplication];
    if (!app || app.applicationState != UIApplicationStateActive) return;

    UIWindow *win = [self keyWindow];
    if (!win) return;

    NSArray<UIView *> *canvases = [self canvasViews];
    BOOL playing = canvases.count > 0;

    [self updateButtonInWindow:win visible:(playing && _panelHost == nil)];
    if (playing) [self applyAlphaToViews:canvases];
}

- (void)applyNow {
    [self applyAlphaToViews:[self canvasViews]];
}

- (void)applyAlphaToViews:(NSArray<UIView *> *)views {
    CGFloat target = _danmakuAlpha;
    for (UIView *v in views) {
        if (v.alpha <= 0.01f) continue;             // App 自己在隐藏弹幕，别抢
        if (fabs(v.alpha - target) > 0.002f) {
            [UIView performWithoutAnimation:^{
                v.alpha = target;
            }];
        }
    }
}

#pragma mark 视图查找

- (UIWindow *)keyWindow {
    UIWindow *fallback = nil;
    for (UIWindow *w in [UIApplication sharedApplication].windows) {
        if (w.isKeyWindow) return w;
        if (!fallback && w.bounds.size.width > 0) fallback = w;
    }
    return fallback;
}

- (NSArray<UIView *> *)canvasViews {
    NSMutableArray<UIView *> *out = [NSMutableArray array];
    for (UIWindow *w in [UIApplication sharedApplication].windows) {
        [self collectCanvasIn:w out:out depth:0];
    }
    return out;
}

- (void)collectCanvasIn:(UIView *)view out:(NSMutableArray<UIView *> *)out depth:(NSInteger)depth {
    if (!view || depth > 40) return;
    NSString *cls = NSStringFromClass(view.class);
    if ([cls containsString:@"BarrageCanvas"]) {
        [out addObject:view];
        return;                                     // 一个 canvas 就够，不必往下钻
    }
    for (UIView *sub in view.subviews) {
        [self collectCanvasIn:sub out:out depth:depth + 1];
    }
}

#pragma mark 悬浮按钮

- (void)updateButtonInWindow:(UIWindow *)win visible:(BOOL)visible {
    if (!_button) {
        _button = [self makeButton];
        [self restoreButtonPositionInWindow:win];
    }
    if (_button.superview != win) [win addSubview:_button];
    _button.hidden = !visible;
    if (!_button.hidden) [win bringSubviewToFront:_button];
}

- (UIButton *)makeButton {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = CGRectMake(0, 0, kButtonSide, kButtonSide);
    b.layer.cornerRadius = kButtonSide / 2.0;
    b.layer.borderWidth = 1.0;
    b.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.35].CGColor;
    b.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.52];
    [b setTitle:@"弹" forState:UIControlStateNormal];
    [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    b.alpha = 0.85;
    [b addTarget:self action:@selector(buttonTapped) forControlEvents:UIControlEventTouchUpInside];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self
                                                                         action:@selector(buttonPanned:)];
    [b addGestureRecognizer:pan];
    return b;
}

- (void)restoreButtonPositionInWindow:(UIWindow *)win {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    CGPoint c;
    if ([d objectForKey:kButtonXKey]) {
        c = CGPointMake([d doubleForKey:kButtonXKey], [d doubleForKey:kButtonYKey]);
    } else {
        c = CGPointMake(win.bounds.size.width - 34.0, win.bounds.size.height * 0.30);
    }
    _button.center = [self clampPoint:c inBounds:win.bounds];
}

- (CGPoint)clampPoint:(CGPoint)p inBounds:(CGRect)b {
    if (b.size.width <= 0 || b.size.height <= 0) return p;
    CGFloat half = kButtonSide / 2.0 + 4.0;
    p.x = MAX(half, MIN(b.size.width - half, p.x));
    p.y = MAX(half, MIN(b.size.height - half, p.y));
    return p;
}

- (void)buttonPanned:(UIPanGestureRecognizer *)g {
    UIView *v = g.view;
    if (!v.superview) return;
    CGPoint t = [g translationInView:v.superview];
    [g setTranslation:CGPointZero inView:v.superview];
    v.center = [self clampPoint:CGPointMake(v.center.x + t.x, v.center.y + t.y)
                        inBounds:v.superview.bounds];

    if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) {
        NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
        [d setDouble:v.center.x forKey:kButtonXKey];
        [d setDouble:v.center.y forKey:kButtonYKey];
        [d synchronize];
    }
}

#pragma mark 面板

- (void)buttonTapped {
    UIWindow *win = [self keyWindow];
    if (!win || _panelHost) return;

    UIControl *dim = [[UIControl alloc] initWithFrame:win.bounds];
    dim.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.45];
    dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [dim addTarget:self action:@selector(dismissPanel) forControlEvents:UIControlEventTouchUpInside];

    CGFloat w = MIN(kPanelWidth, win.bounds.size.width - 40.0);
    DMKPanel *panel = [[DMKPanel alloc] initWithFrame:CGRectMake(0, 0, w, kPanelHeight)];
    panel.center = CGPointMake(CGRectGetMidX(win.bounds), CGRectGetMidY(win.bounds));
    panel.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin  | UIViewAutoresizingFlexibleRightMargin |
                             UIViewAutoresizingFlexibleTopMargin   | UIViewAutoresizingFlexibleBottomMargin;
    [panel setValue:_danmakuAlpha];

    __weak typeof(self) weakSelf = self;
    panel.onChange = ^(CGFloat a) { [weakSelf applyAlpha:a]; };
    panel.onClose  = ^{ [weakSelf dismissPanel]; };

    [dim addSubview:panel];
    [win addSubview:dim];
    _panelHost = dim;

    if (_button) _button.hidden = YES;
}

- (void)dismissPanel {
    [_panelHost removeFromSuperview];
    _panelHost = nil;
}

@end

// 不用 Logos 的 %ctor，改成普通 C constructor：
// 这样同一份源码既能用 Theos 编，也能用裸 clang（Linux/交叉编译）编。
__attribute__((constructor)) static void DMKInit(void) {
    @autoreleasepool {
        [[DMKController shared] start];
    }
}
