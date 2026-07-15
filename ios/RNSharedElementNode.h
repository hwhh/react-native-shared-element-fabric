//
//  RNSharedElementNode.h
//  react-native-shared-element
//

#ifndef RNSharedElementNode_h
#define RNSharedElementNode_h

#import "RNSharedElementDelegate.h"
#import "RNSharedElementNodeKey.h"

@interface RNSharedElementNodeRequest : NSObject
@property (nonatomic, weak, readonly) id token;
@end

@interface RNSharedElementNode : NSObject

@property (nonatomic, readonly) NSNumber* reactTag;
@property (nonatomic, readonly) BOOL isParent;
@property (nonatomic, readonly) RNSharedElementNodeKey* nodeKey;
@property (nonatomic) long refCount;
@property (nonatomic) long hideRefCount;

- (instancetype)initWithKey:(RNSharedElementNodeKey *)nodeKey view:(UIView*)view;
- (instancetype)initWithKey:(RNSharedElementNodeKey*)nodeKey
                        view:(UIView*)view
                 styleConfig:(NSDictionary<NSString*, id>*)styleConfig;
- (void)updateStyleConfig:(NSDictionary<NSString*, id>*)styleConfig;
- (BOOL)isSourceAttached;

- (RNSharedElementNodeRequest*)requestContent:(id<RNSharedElementDelegate>)delegate
                                        token:(id)token;
- (RNSharedElementNodeRequest*)requestStyle:(id<RNSharedElementDelegate>)delegate
                                      token:(id)token;
- (void)cancelRequest:(RNSharedElementNodeRequest*)request;

+ (void) setImageResolvers:(NSArray*) imageResolvers;

@end

#endif
