//
//  RNSharedElementTransitionItem.m
//  react-native-shared-element
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "RNSharedElementTransitionItem.h"

#ifdef DEBUG
#define DebugLog(...) NSLog(__VA_ARGS__)
#else
#define DebugLog(...) (void)0
#endif

@implementation RNSharedElementTransitionItem {
  
  CGRect _visibleLayoutCache;
}
- (instancetype)initWithNodeManager:(RNSharedElementNodeManager*)nodeManager name:(NSString*)name isAncestor:(BOOL)isAncestor
{
  _visibleLayoutCache = CGRectNull;
  _nodeManager = nodeManager;
  _name = name;
  _isAncestor = isAncestor;
  _node = nil;
  _needsLayout = NO;
  _needsContent = NO;
  _content = nil;
  _style = nil;
  _hidden = NO;
  return self;
}

- (void) setNode:(RNSharedElementNode *)node
{
  if (_node == node) {
    if (node != nil) [_nodeManager release:node];
    return;
  }
  if (_node != nil) {
    if (_hidden) _node.hideRefCount--;
    [_nodeManager release:_node];
  }
  _node = node;
  _needsLayout = node != nil;
  _needsContent = !_isAncestor && (node != nil);
  _content = nil;
  _style = nil;
  _hidden = NO;
  _hasCalledOnMeasure = NO;
  _visibleLayoutCache = CGRectNull;
}

- (void) setHidden:(BOOL)hidden
{
  if (_hidden == hidden) return;
  _hidden = hidden;
  if (hidden) {
    _node.hideRefCount++;
  } else {
    _node.hideRefCount--;
  }
}

- (void)restartSession
{
  self.hidden = NO;
  _needsLayout = _node != nil;
  _needsContent = !_isAncestor && (_node != nil);
  _content = nil;
  _style = nil;
  _hasCalledOnMeasure = NO;
  _visibleLayoutCache = CGRectNull;
}

// Re-fetches this item's style/content in place for a retained-capture
// refresh. Unlike -restartSession, the previously captured style/content --
// and therefore any live-view visibility lease already held on their
// behalf -- are left exactly as they are: the twin keeps painting its
// last-known-good pixels and the live source stays exactly as
// concealed/revealed as it already was, until the refreshed values replace
// them atomically (see RNSharedElementTransition's didLoadStyle:/
// didLoadContent:). An idle refresh must never have a frame where neither
// the twin nor the live view holds current pixels.
- (void)beginRetainedRefresh
{
  _needsLayout = _node != nil;
  _needsContent = !_isAncestor && (_node != nil);
  _hasCalledOnMeasure = NO;
  _visibleLayoutCache = CGRectNull;
}

- (BOOL)refreshForRetainedReactivation
{
  if (_node == nil || ![_node isSourceAttached]) return NO;
  [self beginRetainedRefresh];
  return YES;
}

- (CGRect) contentLayoutForContent:(RNSharedElementContent*)content
{
  if (!content || !_style) return CGRectZero;
  return [RNSharedElementContent layoutForRect:_style.layout content:content contentMode:_style.contentMode reverse:NO];
}

- (CGRect) visibleLayoutForAncestor:(RNSharedElementTransitionItem*) ancestor
{
  if (!CGRectIsNull(_visibleLayoutCache) || !_style) return _visibleLayoutCache;
  if (!ancestor.style) return _style.layout;
  
  // Get visible area (some parts may be clipped in a scrollview or something)
  CGRect visibleLayout = _style.layout;
  UIView* superview = _style.view.superview;
  while (superview != nil) {
    if (superview.layer.masksToBounds || (superview.layer.mask != nil)) {
      CGRect superLayout = [superview convertRect:superview.bounds toView:nil];
      CGRect intersectedLayout = CGRectIntersection(visibleLayout, superLayout);
      if (isinf(intersectedLayout.origin.x) || isinf(intersectedLayout.origin.y) || CGRectIsEmpty(intersectedLayout)) {
        if ((visibleLayout.origin.y + visibleLayout.size.height) < superLayout.origin.y) {
          visibleLayout.origin.y = superLayout.origin.y;
          visibleLayout.size.height = 0;
        }
        if (visibleLayout.origin.y > (superLayout.origin.y + superLayout.size.height)) {
          visibleLayout.origin.y = superLayout.origin.y + superLayout.size.height;
          visibleLayout.size.height = 0;
        }
        if ((visibleLayout.origin.x + visibleLayout.size.width) < superLayout.origin.x) {
          visibleLayout.origin.x = superLayout.origin.x;
          visibleLayout.size.width = 0;
        }
        if (visibleLayout.origin.x > (superLayout.origin.x + superLayout.size.width)) {
          visibleLayout.origin.x = superLayout.origin.x + superLayout.size.width;
          visibleLayout.size.width = 0;
        }
        break;
      }
      visibleLayout = intersectedLayout;
    }
    if (superview == ancestor.style.view) break;
    superview = superview.superview;
  }
  _visibleLayoutCache = visibleLayout;
  return visibleLayout;
}


@end
