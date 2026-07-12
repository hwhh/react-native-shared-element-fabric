//
//  RNSharedElementNode.h
//  react-native-shared-element
//

#ifndef RNSharedElementNode_h
#define RNSharedElementNode_h

#import "RNSharedElementDelegate.h"
#import "RNSharedElementNodeKey.h"

@interface RNSharedElementNode : NSObject

@property (nonatomic, readonly) NSNumber* reactTag;
@property (nonatomic, readonly) BOOL isParent;
@property (nonatomic, readonly) RNSharedElementNodeKey* nodeKey;
@property (nonatomic) long refCount;
@property (nonatomic) long hideRefCount;

- (instancetype)initWithKey:(RNSharedElementNodeKey *)nodeKey view:(UIView*)view;

- (void) requestContent:(id <RNSharedElementDelegate>) delegate;
- (void) requestStyle:(id <RNSharedElementDelegate>) delegate;
- (void) cancelRequests:(id <RNSharedElementDelegate>) delegate;

+ (void) setImageResolvers:(NSArray*) imageResolvers;

@end

#endif
