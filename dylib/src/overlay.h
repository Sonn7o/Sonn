// overlay.h —— ESP 覆盖层（UIKit，不依赖 Unity 的 IMGUI）
#pragma once
#import <UIKit/UIKit.h>

@interface H2OverlayView : UIView
+ (instancetype)shared;
- (void)attach;
// entries: @{@"x":@(cx), @"y":@(top), @"w":@(w), @"h":@(h),
//            @"text":NSString, @"color":UIColor}
- (void)updateWithEntries:(NSArray<NSDictionary*>*)entries;
- (void)clear;
@end

@interface H2MenuView : UIView
+ (instancetype)shared;
- (void)attach;
@end
