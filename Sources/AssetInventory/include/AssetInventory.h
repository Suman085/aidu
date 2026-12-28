#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// macOS's own list, as JSON, of what it downloaded for its features, Apple Intelligence's models
/// among them. Nil when this macOS won't say. The files themselves can't be read by any app.
///
/// It asks through a framework Apple doesn't document, which can change with any update. So call it
/// only in a process of its own, where nothing is lost if it crashes or never comes back.
NSData *_Nullable AiduAssetInventory(void);

NS_ASSUME_NONNULL_END
