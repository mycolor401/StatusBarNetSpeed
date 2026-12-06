#import <Preferences/PSListController.h>

@interface StatusBarNetSpeedRootListController : PSListController
@end

@implementation StatusBarNetSpeedRootListController

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    }
    return _specifiers;
}

@end
