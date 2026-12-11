// StatusBarNetSpeed Tweak.x  v1.1.8
// v1.1.8：支持自由定位（posX/posY，-1 = 自动跟随信号柱）；字重取值兼容数字索引

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <substrate.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <sys/types.h>
#import <sys/sysctl.h>
#import <sys/socket.h>
#import <net/if.h>

#ifndef RTM_IFINFO2
#define RTM_IFINFO2 0x12
#endif
#ifndef NET_RT_IFLIST2
#define NET_RT_IFLIST2 6
#endif
#ifndef PF_ROUTE
#define PF_ROUTE 17
#endif
#define SBN_IFT_LOOP 0x18

struct sbn_timeval32 { int32_t tv_sec; int32_t tv_usec; };

struct sbn_if_data64 {
    u_char ifi_type; u_char ifi_typelen; u_char ifi_physical; u_char ifi_addrlen;
    u_char ifi_hdrlen; u_char ifi_recvquota; u_char ifi_xmitquota; u_char ifi_unused1;
    u_int32_t ifi_mtu; u_int32_t ifi_metric;
    u_int64_t ifi_baudrate; u_int64_t ifi_ipackets; u_int64_t ifi_ierrors;
    u_int64_t ifi_opackets; u_int64_t ifi_oerrors; u_int64_t ifi_collisions;
    u_int64_t ifi_ibytes; u_int64_t ifi_obytes; u_int64_t ifi_imcasts; u_int64_t ifi_omcasts;
    u_int64_t ifi_iqdrops; u_int64_t ifi_noproto;
    u_int32_t ifi_recvtiming; u_int32_t ifi_xmittiming;
    struct sbn_timeval32 ifi_lastchange;
};

struct sbn_if_msghdr2 {
    u_short ifm_msglen; u_char ifm_version; u_char ifm_type;
    int32_t ifm_addrs; int32_t ifm_flags;
    u_int16_t ifm_index; u_int16_t ifm_snd_len;
    u_int32_t ifm_snd_maxlen; u_int32_t ifm_snd_drops; u_int32_t ifm_timer;
    struct sbn_if_data64 ifm_data;
};

struct sbn_if_msghdr_min { u_short ifm_msglen; u_char ifm_version; u_char ifm_type; };

static NSString * const kPrefsDomain = @"com.jdev.statusspeed";
static NSString * const kDiagDomain  = @"com.jdev.statusspeed.diag";

static const NSInteger kSpeedLabelTag = 0x534E53;
static const CGFloat kSpeedLabelWidth = 46.0;

static BOOL      gEnabled   = YES;
static NSInteger gDirection = 0;
static CGFloat   gFontSize  = 7.5;
static CGFloat   gFontWeight = UIFontWeightSemibold;
static CGFloat   gOffset    = -1.0;
static CGFloat   gSignalScale = 0.90;
static CGFloat   gSignalLift  = 2.5;

// 位置：<0 表示自动（跟随信号柱），>=0 表示绝对坐标（相对状态栏左上角）
static CGFloat   gPosX = -1.0;
static CGFloat   gPosY = -1.0;

static NSTimer *gTimer = nil;
static NSTimer *gVisTimer = nil;
static unsigned long long gLastDown = 0;
static unsigned long long gLastUp   = 0;
static NSTimeInterval gLastTime = 0;

static UIColor *gLastFgColor = nil;

@interface SBNSpeedLabel : UILabel
@end

@implementation SBNSpeedLabel

- (CGSize)intrinsicContentSize {
    return CGSizeMake(kSpeedLabelWidth, MAX(ceil(gFontSize) + 4.0, 9.0));
}

- (void)setText:(NSString *)text {
    if (text && self.text && [self.text isEqualToString:text]) return;
    [super setText:text];
}

@end

static void SBNSDiag(NSString *key, NSString *value) {
    if (!key) return;
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFStringRef)(value ?: @""),
                             (__bridge CFStringRef)kDiagDomain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)kDiagDomain);
}

static id SBNSPref(NSString *key, id dv) {
    id v = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                       (__bridge CFStringRef)kPrefsDomain));
    if (!v) v = [[[NSUserDefaults alloc] initWithSuiteName:kPrefsDomain] objectForKey:key];
    return v ?: dv;
}

// 字重：兼容字符串（light/regular/...）与数字索引（0~4）
static CGFloat SBNSWeightFromValue(id v) {
    if ([v isKindOfClass:[NSString class]]) {
        NSString *s = (NSString *)v;
        if ([s isEqualToString:@"light"])   return UIFontWeightLight;
        if ([s isEqualToString:@"regular"]) return UIFontWeightRegular;
        if ([s isEqualToString:@"medium"])  return UIFontWeightMedium;
        if ([s isEqualToString:@"bold"])    return UIFontWeightBold;
        if ([s isEqualToString:@"heavy"])   return UIFontWeightHeavy;
        return UIFontWeightSemibold;
    }
    if ([v isKindOfClass:[NSNumber class]]) {
        switch ([(NSNumber *)v integerValue]) {
            case 0: return UIFontWeightLight;
            case 1: return UIFontWeightRegular;
            case 2: return UIFontWeightMedium;
            case 3: return UIFontWeightSemibold;
            case 4: return UIFontWeightBold;
            default: return UIFontWeightSemibold;
        }
    }
    return UIFontWeightSemibold;
}

static void SBNSReloadPrefs(void) {
    id e = SBNSPref(@"enabled", @YES);
    gEnabled = [e respondsToSelector:@selector(boolValue)] ? [e boolValue] : YES;

    id d = SBNSPref(@"direction", @0);
    NSInteger dir = [d respondsToSelector:@selector(integerValue)] ? [d integerValue] : 0;
    gDirection = (dir >= 0 && dir <= 2) ? dir : 0;

    id f = SBNSPref(@"fontSize", @7.5);
    double fs = [f respondsToSelector:@selector(doubleValue)] ? [f doubleValue] : 7.5;
    if (fs < 5.0 || fs > 12.0) fs = 7.5;
    gFontSize = (CGFloat)fs;

    gFontWeight = SBNSWeightFromValue(SBNSPref(@"fontWeight", @"semibold"));

    id o = SBNSPref(@"offset", @(-1.0));
    double ofs = [o respondsToSelector:@selector(doubleValue)] ? [o doubleValue] : -1.0;
    if (ofs < -3.0 || ofs > 10.0) ofs = -1.0;
    gOffset = (CGFloat)ofs;

    id ss = SBNSPref(@"signalScale", @0.90);
    double sc = [ss respondsToSelector:@selector(doubleValue)] ? [ss doubleValue] : 0.90;
    if (sc < 0.7 || sc > 1.0) sc = 0.90;
    gSignalScale = (CGFloat)sc;

    id sl = SBNSPref(@"signalLift", @2.5);
    double lf = [sl respondsToSelector:@selector(doubleValue)] ? [sl doubleValue] : 2.5;
    if (lf < 0.0 || lf > 6.0) lf = 2.5;
    gSignalLift = (CGFloat)lf;

    id px = SBNSPref(@"posX", @(-1.0));
    double x = [px respondsToSelector:@selector(doubleValue)] ? [px doubleValue] : -1.0;
    if (x >= 0.0 && x > 600.0) x = -1.0;
    gPosX = (CGFloat)x;

    id py = SBNSPref(@"posY", @(-1.0));
    double y = [py respondsToSelector:@selector(doubleValue)] ? [py doubleValue] : -1.0;
    if (y >= 0.0 && y > 120.0) y = -1.0;
    gPosY = (CGFloat)y;
}

static void SBNSReadBytes(unsigned long long *down, unsigned long long *up) {
    *down = 0; *up = 0;
    int mib[] = { CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0 };
    size_t len = 0;
    if (sysctl(mib, 6, NULL, &len, NULL, 0) < 0 || len == 0) return;
    char *buf = malloc(len);
    if (!buf) return;
    if (sysctl(mib, 6, buf, &len, NULL, 0) < 0) { free(buf); return; }
    char *ptr = buf; char *end = buf + len;
    while (ptr + sizeof(struct sbn_if_msghdr_min) <= end) {
        struct sbn_if_msghdr_min *hdr = (struct sbn_if_msghdr_min *)ptr;
        if (hdr->ifm_msglen == 0) break;
        if (hdr->ifm_type == RTM_IFINFO2 && ptr + sizeof(struct sbn_if_msghdr2) <= end) {
            struct sbn_if_msghdr2 *ifm2 = (struct sbn_if_msghdr2 *)ptr;
            if (ifm2->ifm_data.ifi_type != SBN_IFT_LOOP) {
                *down += ifm2->ifm_data.ifi_ibytes;
                *up   += ifm2->ifm_data.ifi_obytes;
            }
        }
        ptr += hdr->ifm_msglen;
    }
    free(buf);
}

static NSString *SBNSFormatFull(double bps) {
    double k = bps / 1024.0;
    if (k >= 1024.0) return [NSString stringWithFormat:@"%.1fM/s", k / 1024.0];
    return [NSString stringWithFormat:@"%.1fK/s", k];
}

static NSString *SBNSFormatShort(double bps) {
    double k = bps / 1024.0;
    if (k >= 1024.0) return [NSString stringWithFormat:@"%.1fM", k / 1024.0];
    return [NSString stringWithFormat:@"%.1fK", k];
}

static BOOL SBNSIsSpringBoard(void) {
    static BOOL checked = NO; static BOOL result = NO;
    if (!checked) {
        checked = YES;
        result = [[NSProcessInfo processInfo].processName isEqualToString:@"SpringBoard"];
    }
    return result;
}

static BOOL SBNSShouldSample(void) {
    if (SBNSIsSpringBoard()) return YES;
    Class appCls = NSClassFromString(@"UIApplication");
    if (!appCls) return YES;
    id app = ((id (*)(id, SEL))objc_msgSend)(appCls, @selector(sharedApplication));
    if (!app) return YES;
    if (![app respondsToSelector:@selector(applicationState)]) return YES;
    NSInteger state = ((NSInteger (*)(id, SEL))objc_msgSend)(app, @selector(applicationState));
    return (state == 0);
}

static NSMapTable *SBNSLabelMap(void) {
    static NSMapTable *map = nil;
    if (!map) map = [NSMapTable weakToStrongObjectsMapTable];
    return map;
}

static NSHashTable *SBNSAllLabels(void) {
    static NSHashTable *set = nil;
    if (!set) set = [NSHashTable weakObjectsHashTable];
    return set;
}

static UIView *SBNSStatusBarRoot(UIView *item) {
    Class barClass = NSClassFromString(@"_UIStatusBar");
    UIView *fallback = nil; UIView *v = item;
    while (v) {
        if (barClass && [v isKindOfClass:barClass]) return v;
        if (v.superview) fallback = v.superview;
        v = v.superview;
    }
    return fallback ?: item;
}

static UIColor *SBNSLabelColor(UILabel *l) {
    if (l.attributedText.length > 0) {
        UIColor *c = [l.attributedText attribute:NSForegroundColorAttributeName
                                        atIndex:0 effectiveRange:NULL];
        if ([c isKindOfClass:[UIColor class]]) return c;
    }
    return l.textColor;
}

static UIColor *SBNSFindForeground(UIView *v, int depth) {
    if (depth > 8) return nil;
    if (v.tag == kSpeedLabelTag) return nil;
    if ([v isKindOfClass:[UILabel class]]) {
        UIColor *c = SBNSLabelColor((UILabel *)v);
        if (c && CGColorGetAlpha(c.CGColor) > 0.3) return c;
    }
    for (UIView *sub in v.subviews) {
        UIColor *c = SBNSFindForeground(sub, depth + 1);
        if (c) return c;
    }
    return nil;
}

static CGFloat SBNSLuminance(UIColor *c) {
    if (!c) return 0.0;
    CGFloat r = 1, g = 1, b = 1, a = 1;
    if (![c getRed:&r green:&g blue:&b alpha:&a]) {
        CGFloat w = 1;
        if ([c getWhite:&w alpha:&a]) { r = g = b = w; }
    }
    return 0.299 * r + 0.587 * g + 0.114 * b;
}

static UIColor *SBNSResolveForeground(UIView *root) {
    UIColor *c = SBNSFindForeground(root, 0);
    if (c) {
        gLastFgColor = c;
        return c;
    }
    if (gLastFgColor) return gLastFgColor;
    return [UIColor whiteColor];
}

static BOOL SBNSIsExcludedContext(UIView *v) {
    UIView *cur = v;
    while (cur) {
        NSString *cn = NSStringFromClass([cur class]);
        if ([cn rangeOfString:@"ControlCenter"].location != NSNotFound) return YES;
        if ([cn rangeOfString:@"NotificationCenter"].location != NSNotFound) return YES;
        cur = cur.superview;
    }
    UIWindow *w = v.window;
    if (w) {
        NSString *wn = NSStringFromClass([w class]);
        if ([wn rangeOfString:@"ControlCenter"].location != NSNotFound) return YES;
        if ([wn rangeOfString:@"NotificationCenter"].location != NSNotFound) return YES;
    }
    return NO;
}

static void SBNSTick(void);

static void SBNSEnsureTimer(void) {
    if (gTimer) return;
    gTimer = [NSTimer timerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *t) {
        SBNSTick();
    }];
    [[NSRunLoop mainRunLoop] addTimer:gTimer forMode:NSRunLoopCommonModes];
}

static void SBNSVisibilityCheck(void) {
    SBNSReloadPrefs();
    for (UILabel *l in [SBNSAllLabels() allObjects]) {
        BOOL offscreen = (l.window == nil);
        BOOL excluded = SBNSIsExcludedContext(l);
        BOOL h = (!gEnabled || offscreen || excluded);
        if (l.hidden != h) l.hidden = h;
    }
}

static void SBNSEnsureVisTimer(void) {
    if (gVisTimer) return;
    gVisTimer = [NSTimer timerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *t) {
        SBNSVisibilityCheck();
    }];
    [[NSRunLoop mainRunLoop] addTimer:gVisTimer forMode:NSRunLoopCommonModes];
}

static void SBNSApplyText(NSString *text, BOOL hidden) {
    for (UILabel *l in [SBNSAllLabels() allObjects]) {
        BOOL offscreen = (l.window == nil);
        BOOL excluded = SBNSIsExcludedContext(l);
        BOOL h = hidden || offscreen || excluded;
        if (l.hidden != h) l.hidden = h;
        if (![l.text isEqualToString:text]) l.text = text;
    }
}

static void SBNSTick(void) {
    SBNSReloadPrefs();
    if (!gEnabled || !SBNSShouldSample()) { SBNSApplyText(@"", YES); return; }

    unsigned long long down = 0, up = 0;
    SBNSReadBytes(&down, &up);
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];

    if (gLastTime <= 0.0) {
        gLastDown = down; gLastUp = up; gLastTime = now;
        SBNSApplyText(@"0.0K/s", NO);
        return;
    }

    double dt = now - gLastTime;
    if (dt <= 0.0) dt = 1.0;
    double dBps = (down >= gLastDown) ? (double)(down - gLastDown) / dt : 0.0;
    double uBps = (up   >= gLastUp)   ? (double)(up   - gLastUp)   / dt : 0.0;
    gLastDown = down; gLastUp = up; gLastTime = now;

    NSString *text = nil;
    switch (gDirection) {
        case 1:  text = [@"↑" stringByAppendingString:SBNSFormatFull(uBps)]; break;
        case 2:  text = [NSString stringWithFormat:@"%@|%@",
                         SBNSFormatShort(dBps), SBNSFormatShort(uBps)]; break;
        default: text = SBNSFormatFull(dBps); break;
    }
    SBNSApplyText(text, NO);
}

static void SBNSApplySignalTransform(UIView *signal) {
    if (!signal) return;
    if (fabs(gSignalScale - 1.0) < 0.001 && gSignalLift < 0.01) {
        if (!CGAffineTransformIsIdentity(signal.transform)) {
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            signal.transform = CGAffineTransformIdentity;
            [CATransaction commit];
        }
        return;
    }
    CGAffineTransform t = CGAffineTransformMakeScale(gSignalScale, gSignalScale);
    t = CGAffineTransformConcat(t, CGAffineTransformMakeTranslation(0, -gSignalLift));
    if (!CGAffineTransformEqualToTransform(signal.transform, t)) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        signal.transform = t;
        [CATransaction commit];
    }
}

static UIView *SBNSFindViewContaining(UIView *v, NSString *needle, int depth) {
    if (!v || depth > 6) return nil;
    NSString *cn = NSStringFromClass([v class]);
    if ([cn rangeOfString:needle].location != NSNotFound) return v;
    for (UIView *s in v.subviews) {
        UIView *r = SBNSFindViewContaining(s, needle, depth + 1);
        if (r) return r;
    }
    return nil;
}

static void SBNSLayoutNow(UIView *bar) {
    if (!bar) return;

    UIView *signal = SBNSFindViewContaining(bar, @"CellularSignalView", 0);
    if (!signal) signal = SBNSFindViewContaining(bar, @"WifiSignalView", 0);
    if (!signal) signal = SBNSFindViewContaining(bar, @"SignalView", 0);
    if (!signal) return;

    SBNSApplySignalTransform(signal);

    UIView *root = SBNSStatusBarRoot(signal);
    if (!root) return;

    NSMapTable *map = SBNSLabelMap();
    UILabel *label = [map objectForKey:root];
    if (!label) {
        label = [[SBNSpeedLabel alloc] initWithFrame:CGRectZero];
        label.tag = kSpeedLabelTag;
        label.textAlignment = NSTextAlignmentCenter;
        label.backgroundColor = [UIColor clearColor];
        label.userInteractionEnabled = NO;
        label.lineBreakMode = NSLineBreakByClipping;
        label.adjustsFontSizeToFitWidth = YES;
        label.minimumScaleFactor = 0.75;
        label.text = @"0.0K/s";
        label.layer.shadowColor = [UIColor blackColor].CGColor;
        label.layer.shadowRadius = 0.5;
        label.layer.shadowOffset = CGSizeMake(0.0, 0.5);
        [map setObject:label forKey:root];
        [SBNSAllLabels() addObject:label];
    }
    if (label.superview != root) {
        [label removeFromSuperview];
        [root addSubview:label];
    }

    UIFont *font = [UIFont monospacedDigitSystemFontOfSize:gFontSize
                                                    weight:gFontWeight];
    if (![label.font isEqual:font]) label.font = font;

    UIColor *fg = SBNSResolveForeground(root);
    if (![label.textColor isEqual:fg]) label.textColor = fg;

    CGFloat lum = SBNSLuminance(fg);
    CGFloat wantShadow = (lum > 0.6) ? 0.35 : 0.0;
    if (fabs(label.layer.shadowOpacity - wantShadow) > 0.01) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        label.layer.shadowOpacity = wantShadow;
        [CATransaction commit];
    }

    CGRect itemRect = [signal convertRect:signal.bounds toView:root];
    if (itemRect.size.width > 1.0 && itemRect.size.height > 1.0) {
        CGFloat h = MAX(ceil(gFontSize) + 4.0, 9.0);

        CGFloat x, y;
        if (gPosX >= 0.0) x = gPosX;                                    // 绝对坐标
        else x = CGRectGetMidX(itemRect) - kSpeedLabelWidth / 2.0;      // 跟随信号柱居中

        if (gPosY >= 0.0) y = gPosY;                                    // 绝对坐标
        else y = CGRectGetMaxY(itemRect) - gOffset;                     // 信号柱下方 + 偏移

        CGRect f = CGRectMake(x, y, kSpeedLabelWidth, h);
        if (!CGRectEqualToRect(label.frame, f)) label.frame = f;
    }

    BOOL excluded = SBNSIsExcludedContext(root);
    label.hidden = (!gEnabled || excluded);

    SBNSEnsureTimer();
    SBNSEnsureVisTimer();
}

static void SBNSScheduleLayout(UIView *bar) {
    if (!bar) return;
    __weak UIView *weakBar = bar;
    dispatch_async(dispatch_get_main_queue(), ^{
        SBNSLayoutNow(weakBar);
    });
}

%hook _UIStatusBar

- (void)layoutSubviews {
    %orig;
    SBNSReloadPrefs();
    SBNSScheduleLayout((UIView *)self);
}

%end

%hook _UIStatusBarCellularSignalView

- (void)layoutSubviews {
    %orig;
    SBNSApplySignalTransform((UIView *)self);
}

%end

%hook _UIStatusBarWifiSignalView

- (void)layoutSubviews {
    %orig;
    SBNSApplySignalTransform((UIView *)self);
}

%end

%ctor {
    SBNSDiag(@"ctor", [NSString stringWithFormat:@"%@ pid=%d %@",
                       [NSProcessInfo processInfo].processName,
                       getpid(), [NSDate date]]);
}
