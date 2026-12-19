// HA Panel — natywne opakowanie (WKWebView) dla panelu
// home-assistant-legacy-ipad-dashboard na iPada 4 (iOS 10.3.3, armv7).
//
// - pełny ekran, bez paska stanu, ekran nigdy nie gaśnie,
// - adres HA zapamiętany w NSUserDefaults (pierwsze uruchomienie pyta o adres,
//   można też zmienić w Ustawieniach iOS → HA Panel),
// - przytrzymanie 3 palcami przez 2 s: menu (odśwież / zmień adres),
// - gdy HA nie odpowiada lub WebKit się wysypie — automatyczne ponowienie,
// - most do strony: webkit.messageHandlers.hapanel.postMessage({brightness: 0..1 | 'restore'})
//   ustawia prawdziwą jasność podświetlenia (przyciemnianie, tryb nocny).

#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>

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
        initWithSource:@"window.HAPanelNative={version:1};"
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
    id b = ((NSDictionary *)m.body)[@"brightness"];
    if ([b isKindOfClass:[NSString class]] && [b isEqualToString:@"restore"]) {
        [self restoreBrightness];
    } else if ([b isKindOfClass:[NSNumber class]]) {
        CGFloat v = MAX(0.0, MIN(1.0, [b doubleValue]));
        if (self.savedBrightness < 0) self.savedBrightness = [UIScreen mainScreen].brightness;
        [UIScreen mainScreen].brightness = v;
    }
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
