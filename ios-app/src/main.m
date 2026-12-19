// HA Panel — natywne opakowanie (WKWebView) dla panelu
// home-assistant-legacy-ipad-dashboard na iPada 4 (iOS 10.3.3, armv7).
//
// - pełny ekran, bez paska stanu, ekran nigdy nie gaśnie,
// - adres HA zapamiętany w NSUserDefaults (pierwsze uruchomienie pyta o adres,
//   można też zmienić w Ustawieniach iOS → HA Panel),
// - przytrzymanie 3 palcami przez 2 s: menu (odśwież / zmień adres),
// - gdy HA nie odpowiada lub WebKit się wysypie — automatyczne ponowienie,
// - most do strony: webkit.messageHandlers.hapanel.postMessage({brightness: 0..1 | 'restore'})
//   ustawia prawdziwą jasność podświetlenia (przyciemnianie, tryb nocny),
// - postMessage({cam:{list:[{name,url}], index}}) otwiera natywny podgląd kamery na żywo
//   (strona pyta o świeży adres przez window.haNativeCamUrl(i), dostaje haNativeCam(true/false)).

#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import <ImageIO/ImageIO.h>

static NSString *const kURLKey  = @"ha_url";
static NSString *const kPathKey = @"ha_path";
static const NSTimeInterval kRetryDelay = 10.0;

// WKUserContentController trzyma handler na stałe — pośrednik ze słabą referencją, żeby nie było cyklu.
@interface WeakScriptHandler : NSObject <WKScriptMessageHandler>
@property (nonatomic, weak) id<WKScriptMessageHandler> target;
@end
@implementation WeakScriptHandler
- (void)userContentController:(WKUserContentController *)c didReceiveScriptMessage:(WKScriptMessage *)m {
    [self.target userContentController:c didReceiveScriptMessage:m];
}
@end

#pragma mark - Natywny podgląd kamery (MJPEG)

// Pełnoekranowy podgląd na żywo: strumień MJPEG z HA (camera_proxy_stream) dzielony na klatki,
// dekodowanie w tle od razu w rozmiarze ekranu (ImageIO), na ekranie zawsze najnowsza klatka.
// Stuknięcie zamyka, przesunięcie w lewo/prawo przełącza kamerę, samo zamyka się po 10 min.
@interface CameraViewController : UIViewController <NSURLSessionDataDelegate>
@property (nonatomic, copy) NSArray *cams;          // [{name, url}]
@property (nonatomic, assign) NSInteger index;
@property (nonatomic, copy) void (^urlProvider)(NSInteger index, void (^done)(NSString *url));
@property (nonatomic, copy) void (^onClose)(void);
@end

@interface CameraViewController ()
@property (nonatomic, strong) UIImageView *imageView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *infoLabel;
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) NSURLSessionDataTask *task;
@property (nonatomic, strong) NSMutableData *buffer;   // tylko na kolejce sesji
@property (nonatomic, strong) NSData *pendingFrame;    // tylko na decodeQueue
@property (nonatomic, assign) BOOL decoding;           // tylko na decodeQueue
@property (nonatomic, strong) dispatch_queue_t decodeQueue;
@property (nonatomic, assign) NSUInteger generation;   // odrzuca klatki ze starego połączenia
@property (nonatomic, strong) NSTimer *watchdog;
@property (nonatomic, strong) NSTimer *autoClose;
@property (nonatomic, assign) NSTimeInterval lastFrameAt;
@property (nonatomic, assign) BOOL closing;
@end

@implementation CameraViewController

- (void)loadView {
    UIView *v = [[UIView alloc] initWithFrame:[UIScreen mainScreen].bounds];
    v.backgroundColor = [UIColor blackColor];
    self.view = v;
    self.imageView = [[UIImageView alloc] initWithFrame:v.bounds];
    self.imageView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.imageView.contentMode = UIViewContentModeScaleAspectFit;
    [v addSubview:self.imageView];

    self.titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(20, 18, 600, 34)];
    self.titleLabel.textColor = [UIColor whiteColor];
    self.titleLabel.font = [UIFont boldSystemFontOfSize:20];
    self.titleLabel.shadowColor = [UIColor colorWithWhite:0 alpha:0.8];
    self.titleLabel.shadowOffset = CGSizeMake(0, 1);
    [v addSubview:self.titleLabel];

    self.infoLabel = [[UILabel alloc] initWithFrame:CGRectInset(v.bounds, 40, 40)];
    self.infoLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.infoLabel.textColor = [UIColor colorWithWhite:0.7 alpha:1];
    self.infoLabel.font = [UIFont systemFontOfSize:20];
    self.infoLabel.textAlignment = NSTextAlignmentCenter;
    self.infoLabel.numberOfLines = 0;
    [v addSubview:self.infoLabel];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(close)];
    [v addGestureRecognizer:tap];
    UISwipeGestureRecognizer *l = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(swipe:)];
    l.direction = UISwipeGestureRecognizerDirectionLeft;
    [v addGestureRecognizer:l];
    UISwipeGestureRecognizer *r = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(swipe:)];
    r.direction = UISwipeGestureRecognizerDirectionRight;
    [v addGestureRecognizer:r];
    [tap requireGestureRecognizerToFail:l];
    [tap requireGestureRecognizerToFail:r];

    self.decodeQueue = dispatch_queue_create("hapanel.cam.decode", DISPATCH_QUEUE_SERIAL);
}

- (BOOL)prefersStatusBarHidden { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskAll; }

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    NSOperationQueue *q = [[NSOperationQueue alloc] init];
    q.maxConcurrentOperationCount = 1;
    NSURLSessionConfiguration *c = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    c.timeoutIntervalForRequest = 20;
    c.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    self.session = [NSURLSession sessionWithConfiguration:c delegate:self delegateQueue:q];
    self.watchdog = [NSTimer scheduledTimerWithTimeInterval:3 target:self selector:@selector(checkStalled) userInfo:nil repeats:YES];
    self.autoClose = [NSTimer scheduledTimerWithTimeInterval:600 target:self selector:@selector(close) userInfo:nil repeats:NO];
    [self startWithURL:[self currentCam][@"url"]];
}

- (NSDictionary *)currentCam {
    if (self.index < 0 || self.index >= (NSInteger)self.cams.count) return nil;
    id c = self.cams[self.index];
    return [c isKindOfClass:[NSDictionary class]] ? c : nil;
}

- (void)startWithURL:(NSString *)url {
    [self.task cancel];
    self.task = nil;
    self.generation++;
    NSDictionary *cam = [self currentCam];
    NSString *name = [cam[@"name"] isKindOfClass:[NSString class]] ? cam[@"name"] : @"Kamera";
    self.titleLabel.text = [NSString stringWithFormat:@"%@  ● na żywo%@", name,
        self.cams.count > 1 ? [NSString stringWithFormat:@"   %ld/%lu", (long)self.index + 1, (unsigned long)self.cams.count] : @""];
    self.lastFrameAt = [NSDate timeIntervalSinceReferenceDate];
    NSURL *u = [url isKindOfClass:[NSString class]] ? [NSURL URLWithString:url] : nil;
    if (!u) { self.infoLabel.text = @"Brak adresu kamery\n(stuknij, aby zamknąć)"; return; }
    if (!self.imageView.image) self.infoLabel.text = @"Łączę z kamerą…";
    NSOperationQueue *q = self.session.delegateQueue;
    [q addOperationWithBlock:^{ self.buffer = [NSMutableData data]; }];
    self.task = [self.session dataTaskWithURL:u];
    self.task.taskDescription = [NSString stringWithFormat:@"%lu", (unsigned long)self.generation];
    [self.task resume];
}

// Brak klatek przez 12 s → nowy adres od strony (token kamery zmienia się co kilka minut) i ponowne połączenie
- (void)checkStalled {
    if (self.closing) return;
    if ([NSDate timeIntervalSinceReferenceDate] - self.lastFrameAt < 12) return;
    self.infoLabel.text = @"Brak obrazu — łączę ponownie…";
    [self reconnect];
}

- (void)reconnect {
    self.lastFrameAt = [NSDate timeIntervalSinceReferenceDate];
    __weak typeof(self) ws = self;
    NSInteger idx = self.index;
    if (self.urlProvider) {
        self.urlProvider(idx, ^(NSString *url) {
            if (!ws || ws.closing || ws.index != idx) return;
            [ws startWithURL:url.length ? url : [ws currentCam][@"url"]];
        });
    } else {
        [self startWithURL:[self currentCam][@"url"]];
    }
}

- (void)swipe:(UISwipeGestureRecognizer *)g {
    if (self.cams.count < 2) return;
    NSInteger n = (NSInteger)self.cams.count;
    self.index = (self.index + (g.direction == UISwipeGestureRecognizerDirectionLeft ? 1 : n - 1)) % n;
    self.imageView.image = nil;
    [self reconnect];
    [self.autoClose setFireDate:[NSDate dateWithTimeIntervalSinceNow:600]];
}

- (void)close {
    if (self.closing) return;
    self.closing = YES;
    [self.watchdog invalidate];
    [self.autoClose invalidate];
    [self.task cancel];
    [self.session invalidateAndCancel];
    void (^done)(void) = self.onClose;
    [self.presentingViewController dismissViewControllerAnimated:YES completion:^{ if (done) done(); }];
}

#pragma mark Strumień

- (void)URLSession:(NSURLSession *)s dataTask:(NSURLSessionDataTask *)t didReceiveData:(NSData *)data {
    if ((NSUInteger)[t.taskDescription integerValue] != self.generation) return;
    NSMutableData *b = self.buffer;
    [b appendData:data];
    // Kolejne klatki: SOI (FF D8) … EOI (FF D9); bierzemy ostatnią pełną, starsze odrzucamy
    const unsigned char *p = b.bytes;
    NSUInteger len = b.length, i = 0, start = NSNotFound, consumed = 0;
    NSData *latest = nil;
    while (i + 1 < len) {
        if (p[i] == 0xFF) {
            if (p[i + 1] == 0xD8 && start == NSNotFound) start = i;
            else if (p[i + 1] == 0xD9 && start != NSNotFound) {
                latest = [b subdataWithRange:NSMakeRange(start, i + 2 - start)];
                consumed = i + 2;
                start = NSNotFound;
            }
        }
        i++;
    }
    if (consumed) [b replaceBytesInRange:NSMakeRange(0, consumed) withBytes:NULL length:0];
    else if (start == NSNotFound && len > 4096) [b replaceBytesInRange:NSMakeRange(0, len - 2) withBytes:NULL length:0];
    if (b.length > 4 * 1024 * 1024) [b setLength:0]; // zabezpieczenie przed uszkodzonym strumieniem
    if (latest) [self enqueueFrame:latest generation:[t.taskDescription integerValue]];
}

- (void)URLSession:(NSURLSession *)s task:(NSURLSessionTask *)t didCompleteWithError:(NSError *)e {
    if ((NSUInteger)[t.taskDescription integerValue] != self.generation) return;
    if ([e.domain isEqualToString:NSURLErrorDomain] && e.code == NSURLErrorCancelled) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.closing) return;
        self.infoLabel.text = @"Połączenie przerwane — łączę ponownie…";
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (!self.closing) [self reconnect];
        });
    });
}

- (void)enqueueFrame:(NSData *)jpeg generation:(NSInteger)gen {
    CGFloat scale = [UIScreen mainScreen].scale;
    CGSize sz = [UIScreen mainScreen].bounds.size;
    NSInteger maxPx = (NSInteger)(MAX(sz.width, sz.height) * scale);
    dispatch_async(self.decodeQueue, ^{
        self.pendingFrame = jpeg;
        if (self.decoding) return;      // dekoder zajęty — weźmie najnowszą klatkę, gdy skończy
        self.decoding = YES;
        while (self.pendingFrame) {
            NSData *d = self.pendingFrame;
            self.pendingFrame = nil;
            UIImage *img = nil;
            CGImageSourceRef src = CGImageSourceCreateWithData((__bridge CFDataRef)d, NULL);
            if (src) {
                NSDictionary *o = @{ (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                                     (id)kCGImageSourceThumbnailMaxPixelSize: @(maxPx),
                                     (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
                                     (id)kCGImageSourceShouldCacheImmediately: @YES };
                CGImageRef cg = CGImageSourceCreateThumbnailAtIndex(src, 0, (__bridge CFDictionaryRef)o);
                if (cg) { img = [UIImage imageWithCGImage:cg scale:scale orientation:UIImageOrientationUp]; CGImageRelease(cg); }
                CFRelease(src);
            }
            if (img) {
                dispatch_sync(dispatch_get_main_queue(), ^{
                    if (self.closing || (NSUInteger)gen != self.generation) return;
                    self.imageView.image = img;
                    self.infoLabel.text = nil;
                    self.lastFrameAt = [NSDate timeIntervalSinceReferenceDate];
                });
            }
        }
        self.decoding = NO;
    });
}

@end

@interface PanelViewController : UIViewController <WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler>
@property (nonatomic, strong) WKWebView *webView;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) NSTimer *retryTimer;
@property (nonatomic, copy) NSString *loadedURL;
@property (nonatomic, assign) BOOL askingForURL;
@property (nonatomic, assign) CGFloat savedBrightness; // < 0: jasność nie jest zmieniona przez panel
- (void)reloadIfSettingsChanged;
- (void)restoreBrightness;
- (void)notifyPageResumed;
@end

@implementation PanelViewController

- (void)loadView {
    UIView *root = [[UIView alloc] initWithFrame:[UIScreen mainScreen].bounds];
    root.backgroundColor = [UIColor blackColor];
    self.view = root;

    WKWebViewConfiguration *cfg = [[WKWebViewConfiguration alloc] init];
    cfg.allowsInlineMediaPlayback = YES;
    cfg.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeNone;
    cfg.websiteDataStore = [WKWebsiteDataStore defaultDataStore]; // trwały localStorage (token HA)
    self.savedBrightness = -1;
    WeakScriptHandler *bridge = [[WeakScriptHandler alloc] init];
    bridge.target = self;
    [cfg.userContentController addScriptMessageHandler:bridge name:@"hapanel"];
    [cfg.userContentController addUserScript:[[WKUserScript alloc]
        initWithSource:@"window.HAPanelNative={version:2,cams:true};"
        injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES]];

    self.webView = [[WKWebView alloc] initWithFrame:root.bounds configuration:cfg];
    self.webView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.webView.navigationDelegate = self;
    self.webView.UIDelegate = self;
    self.webView.opaque = NO;
    self.webView.backgroundColor = [UIColor blackColor];
    self.webView.scrollView.backgroundColor = [UIColor blackColor];
    self.webView.scrollView.bounces = NO;
    self.webView.allowsLinkPreview = NO;
    [root addSubview:self.webView];

    self.statusLabel = [[UILabel alloc] initWithFrame:CGRectInset(root.bounds, 40, 40)];
    self.statusLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.statusLabel.textColor = [UIColor colorWithWhite:0.75 alpha:1];
    self.statusLabel.font = [UIFont systemFontOfSize:22];
    self.statusLabel.textAlignment = NSTextAlignmentCenter;
    self.statusLabel.numberOfLines = 0;
    self.statusLabel.hidden = YES;
    [root addSubview:self.statusLabel];

    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(showMenu:)];
    lp.numberOfTouchesRequired = 3;
    lp.minimumPressDuration = 2.0;
    [root addGestureRecognizer:lp];
}

- (BOOL)prefersStatusBarHidden { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskAll; }

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (!self.loadedURL) [self loadPanel];
}

#pragma mark - Adres

- (NSString *)baseURL {
    NSString *s = [[NSUserDefaults standardUserDefaults] stringForKey:kURLKey];
    s = [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (s.length == 0) return nil;
    if (![s hasPrefix:@"http://"] && ![s hasPrefix:@"https://"]) s = [@"http://" stringByAppendingString:s];
    while ([s hasSuffix:@"/"]) s = [s substringToIndex:s.length - 1];
    return s;
}

- (NSString *)panelURL {
    NSString *base = [self baseURL];
    if (!base) return nil;
    // Pełny adres do strony (np. .../local/ipad.html) zostawiamy bez zmian.
    if ([base rangeOfString:@".html"].location != NSNotFound) return base;
    NSString *path = [[NSUserDefaults standardUserDefaults] stringForKey:kPathKey];
    if (path.length == 0) path = @"/local/ipad.html";
    if (![path hasPrefix:@"/"]) path = [@"/" stringByAppendingString:path];
    return [base stringByAppendingString:path];
}

- (void)loadPanel {
    [self.retryTimer invalidate];
    self.retryTimer = nil;
    NSString *urlString = [self panelURL];
    NSURL *url = urlString ? [NSURL URLWithString:urlString] : nil;
    if (!url) { [self askForURL]; return; }
    self.loadedURL = urlString;
    [self showStatus:nil];
    [self.webView loadRequest:[NSURLRequest requestWithURL:url
                                               cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                           timeoutInterval:20]];
}

- (void)reloadIfSettingsChanged {
    NSString *now = [self panelURL];
    if (now && self.loadedURL && ![now isEqualToString:self.loadedURL]) [self loadPanel];
}

- (void)askForURL {
    if (self.askingForURL || self.presentedViewController) return;
    self.askingForURL = YES;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Adres Home Assistant"
        message:@"Np. http://192.168.1.10:8123\nPanel otworzy się z /local/ipad.html"
        preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) ws = self;
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"http://homeassistant.local:8123";
        tf.text = [[NSUserDefaults standardUserDefaults] stringForKey:kURLKey];
        tf.keyboardType = UIKeyboardTypeURL;
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
        tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"Zapisz" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        ws.askingForURL = NO;
        NSString *v = a.textFields.firstObject.text;
        [[NSUserDefaults standardUserDefaults] setObject:(v ?: @"") forKey:kURLKey];
        [[NSUserDefaults standardUserDefaults] synchronize];
        [ws loadPanel];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)showMenu:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan || self.presentedViewController) return;
    UIAlertController *m = [UIAlertController alertControllerWithTitle:@"HA Panel"
        message:[self panelURL] preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) ws = self;
    [m addAction:[UIAlertAction actionWithTitle:@"Odśwież" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        [ws loadPanel];
    }]];
    [m addAction:[UIAlertAction actionWithTitle:@"Zmień adres HA" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        [ws askForURL];
    }]];
    [m addAction:[UIAlertAction actionWithTitle:@"Anuluj" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:m animated:YES completion:nil];
}

#pragma mark - Jasność ekranu (most JS → natywny)

- (void)userContentController:(WKUserContentController *)c didReceiveScriptMessage:(WKScriptMessage *)m {
    if (![m.name isEqualToString:@"hapanel"] || ![m.body isKindOfClass:[NSDictionary class]]) return;
    id cam = ((NSDictionary *)m.body)[@"cam"];
    if ([cam isKindOfClass:[NSDictionary class]]) { [self openCamera:cam]; return; }
    id b = ((NSDictionary *)m.body)[@"brightness"];
    if ([b isKindOfClass:[NSString class]] && [b isEqualToString:@"restore"]) {
        [self restoreBrightness];
    } else if ([b isKindOfClass:[NSNumber class]]) {
        CGFloat v = MAX(0.0, MIN(1.0, [b doubleValue]));
        if (self.savedBrightness < 0) self.savedBrightness = [UIScreen mainScreen].brightness;
        [UIScreen mainScreen].brightness = v;
    }
}

- (void)openCamera:(NSDictionary *)cam {
    NSArray *list = [cam[@"list"] isKindOfClass:[NSArray class]] ? cam[@"list"] : nil;
    if (!list.count || self.presentedViewController) return;
    CameraViewController *c = [[CameraViewController alloc] init];
    c.cams = list;
    c.index = [cam[@"index"] isKindOfClass:[NSNumber class]] ? MAX(0, MIN((NSInteger)list.count - 1, [cam[@"index"] integerValue])) : 0;
    c.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    __weak typeof(self) ws = self;
    c.urlProvider = ^(NSInteger idx, void (^done)(NSString *)) {
        NSString *js = [NSString stringWithFormat:@"window.haNativeCamUrl?window.haNativeCamUrl(%ld):''", (long)idx];
        [ws.webView evaluateJavaScript:js completionHandler:^(id r, NSError *e) {
            done([r isKindOfClass:[NSString class]] ? r : nil);
        }];
    };
    c.onClose = ^{ [ws.webView evaluateJavaScript:@"window.haNativeCam&&window.haNativeCam(false);" completionHandler:nil]; };
    [self.webView evaluateJavaScript:@"window.haNativeCam&&window.haNativeCam(true);" completionHandler:nil];
    [self presentViewController:c animated:YES completion:nil];
}

- (void)restoreBrightness {
    if (self.savedBrightness < 0) return;
    [UIScreen mainScreen].brightness = self.savedBrightness;
    self.savedBrightness = -1;
}

- (void)notifyPageResumed {
    [self.webView evaluateJavaScript:@"window.haPanelResume&&window.haPanelResume();" completionHandler:nil];
}

#pragma mark - Błędy i ponawianie

- (void)showStatus:(NSString *)text {
    self.statusLabel.text = text;
    self.statusLabel.hidden = (text == nil);
}

- (void)scheduleRetryAfterError:(NSError *)error {
    if ([error.domain isEqualToString:NSURLErrorDomain] && error.code == NSURLErrorCancelled) return;
    [self showStatus:[NSString stringWithFormat:@"Brak połączenia z Home Assistant\n%@\n\n%@\n\nPonowienie za %d s…\n(3 palce, przytrzymaj 2 s — menu)",
                      self.loadedURL ?: @"", error.localizedDescription ?: @"", (int)kRetryDelay]];
    [self.retryTimer invalidate];
    self.retryTimer = [NSTimer scheduledTimerWithTimeInterval:kRetryDelay target:self
                                                     selector:@selector(loadPanel) userInfo:nil repeats:NO];
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    [self showStatus:nil];
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    [self scheduleRetryAfterError:error];
}

- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    [self scheduleRetryAfterError:error];
}

- (void)webViewWebContentProcessDidTerminate:(WKWebView *)webView {
    // iPad 4 ma 1 GB RAM — WebKit potrafi zostać ubity; po prostu wczytaj panel ponownie.
    [self loadPanel];
}

#pragma mark - alert()/confirm()/prompt() ze strony

- (void)webView:(WKWebView *)webView runJavaScriptAlertPanelWithMessage:(NSString *)message
    initiatedByFrame:(WKFrameInfo *)frame completionHandler:(void (^)(void))completionHandler {
    if (self.presentedViewController) { completionHandler(); return; }
    UIAlertController *a = [UIAlertController alertControllerWithTitle:nil message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { completionHandler(); }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)webView:(WKWebView *)webView runJavaScriptConfirmPanelWithMessage:(NSString *)message
    initiatedByFrame:(WKFrameInfo *)frame completionHandler:(void (^)(BOOL))completionHandler {
    if (self.presentedViewController) { completionHandler(NO); return; }
    UIAlertController *a = [UIAlertController alertControllerWithTitle:nil message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Anuluj" style:UIAlertActionStyleCancel handler:^(UIAlertAction *x) { completionHandler(NO); }]];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { completionHandler(YES); }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)webView:(WKWebView *)webView runJavaScriptTextInputPanelWithPrompt:(NSString *)prompt
    defaultText:(NSString *)defaultText initiatedByFrame:(WKFrameInfo *)frame
    completionHandler:(void (^)(NSString *))completionHandler {
    if (self.presentedViewController) { completionHandler(nil); return; }
    UIAlertController *a = [UIAlertController alertControllerWithTitle:nil message:prompt preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.text = defaultText; }];
    [a addAction:[UIAlertAction actionWithTitle:@"Anuluj" style:UIAlertActionStyleCancel handler:^(UIAlertAction *x) { completionHandler(nil); }]];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        completionHandler(a.textFields.firstObject.text);
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

// Linki target=_blank otwieramy w tym samym widoku zamiast je gubić.
- (WKWebView *)webView:(WKWebView *)webView createWebViewWithConfiguration:(WKWebViewConfiguration *)configuration
   forNavigationAction:(WKNavigationAction *)navigationAction windowFeatures:(WKWindowFeatures *)windowFeatures {
    if (!navigationAction.targetFrame.isMainFrame) [webView loadRequest:navigationAction.request];
    return nil;
}

@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) PanelViewController *panel;
@end

@implementation AppDelegate

- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{ kPathKey: @"/local/ipad.html" }];
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.backgroundColor = [UIColor blackColor];
    self.panel = [[PanelViewController alloc] init];
    self.window.rootViewController = self.panel;
    [self.window makeKeyAndVisible];
    app.idleTimerDisabled = YES;
    return YES;
}

- (void)applicationDidBecomeActive:(UIApplication *)app {
    app.idleTimerDisabled = YES;
    [self.panel reloadIfSettingsChanged]; // adres mógł zostać zmieniony w Ustawieniach iOS
    [self.panel notifyPageResumed];       // strona ustawi z powrotem jasność (noc / wygaszenie)
}

- (void)applicationWillResignActive:(UIApplication *)app {
    // Wyjście z aplikacji nie może zostawić iPada z wygaszonym podświetleniem.
    [self.panel restoreBrightness];
}

@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([AppDelegate class]));
    }
}
