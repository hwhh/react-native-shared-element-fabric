//
//  RNSharedElementDelegate.h
//  react-native-shared-element
//

#ifndef RNSharedElementDelegate_h
#define RNSharedElementDelegate_h

#import "RNSharedElementStyle.h"
#import "RNSharedElementContent.h"
#import "RNSharedElementTypes.h"

@class RNSharedElementNodeRequest;

@protocol RNSharedElementDelegate
- (void)didLoadStyle:(RNSharedElementStyle*)style
                node:(id)node
             request:(RNSharedElementNodeRequest*)request;
- (void)didLoadContent:(RNSharedElementContent*)content
                  node:(id)node
               request:(RNSharedElementNodeRequest*)request;
@end

#endif
