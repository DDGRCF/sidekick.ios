#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN
@interface DesktopPeer : NSObject
@property(nonatomic, readonly) UIView *surface;
@property(nonatomic, readonly) NSInteger permissions;
@property(nonatomic, readonly) BOOL rendered;
@property(nonatomic, readonly) BOOL failed;
@property(nonatomic, readonly, nullable) NSString *answer;
- (void)negotiate:(NSString *)offer;
- (NSArray<NSString *> *)drain;
- (void)accept:(NSString *)candidate;
- (BOOL)transmit:(NSString *)message;
- (void)shutdown;
@end
NS_ASSUME_NONNULL_END
