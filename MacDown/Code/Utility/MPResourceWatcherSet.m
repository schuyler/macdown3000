//
//  MPResourceWatcherSet.m
//  MacDown 3000
//
//  Manages a set of file watchers for local resources referenced in HTML.
//  Related to GitHub issue #110.
//

#import "MPResourceWatcherSet.h"
#import "MPFileWatcher.h"

@interface MPResourceWatcherSet ()
@property (copy) NSSet<NSString *> *requestedPaths;
@property (strong) NSMutableDictionary<NSString *, NSUUID *> *watcherTokens;
@property (strong) NSMutableDictionary<NSString *, MPFileWatcher *> *watchers;
@end

@implementation MPResourceWatcherSet

- (instancetype)init
{
    self = [super init];
    if (self) {
        self.watchers = [NSMutableDictionary dictionary];
        self.watcherTokens = [NSMutableDictionary dictionary];
    }
    return self;
}

- (void)dealloc
{
    [self stopAll];
}

- (NSSet<NSString *> *)watchedPaths
{
    return [NSSet setWithArray:self.watchers.allKeys];
}

- (NSSet<NSString *> *)updateWatchedPaths:(NSSet<NSString *> *)paths
{
    self.requestedPaths = [paths copy];
    NSSet *currentPaths = [NSSet setWithArray:self.watchers.allKeys];

    // Remove watchers for paths no longer referenced
    NSMutableSet *toRemove = [currentPaths mutableCopy];
    [toRemove minusSet:paths];
    for (NSString *path in toRemove)
    {
        [self.watchers[path] stopWatching];
        [self.watchers removeObjectForKey:path];
        [self.watcherTokens removeObjectForKey:path];
    }

    // Add watchers for new paths
    NSMutableSet *toAdd = [paths mutableCopy];
    [toAdd minusSet:currentPaths];
    NSMutableSet *added = [NSMutableSet set];
    for (NSString *path in toAdd)
    {
        if ([self addWatcherForPath:path])
            [added addObject:path];
    }
    return added;
}

// Returns YES if a watcher for the path started and was stored.
- (BOOL)addWatcherForPath:(NSString *)path
{
    // Skip paths that cannot receive vnode watchers (nil/empty or on a remote
    // volume) before constructing a watcher, mirroring the guard in
    // -[MPDocument startFileWatching]. Related to #478.
    if (![self.requestedPaths containsObject:path] || self.watchers[path]
            || ![MPFileWatcher canWatchPath:path])
        return NO;

    __weak MPResourceWatcherSet *weakSelf = self;
    NSString *watchedPath = [path copy];

    NSUUID *token = NSUUID.UUID;
    self.watcherTokens[path] = token;
    __block __weak MPFileWatcher *weakWatcher = nil;
    MPFileWatcher *watcher = [[MPFileWatcher alloc] initWithPath:path
        handler:^(NSString *p) {
            MPResourceWatcherSet *strongSelf = weakSelf;
            if (strongSelf && strongSelf.watchers[watchedPath] == weakWatcher
                    && [strongSelf.watcherTokens[watchedPath] isEqual:token])
                [strongSelf.delegate resourceWatcherSet:strongSelf
                                  didDetectChangeAtPath:p];
        }
        cancelHandler:^(NSString *p) {
            MPResourceWatcherSet *cancelSelf = weakSelf;
            if (!cancelSelf || cancelSelf.watchers[watchedPath] != weakWatcher
                    || ![cancelSelf.watcherTokens[watchedPath] isEqual:token])
                return;
            [cancelSelf.watchers removeObjectForKey:watchedPath];
            // File was deleted or renamed (e.g. atomic save by external editor).
            // Wait briefly for the rename to complete, then restart watching the
            // new inode at the same path and notify the delegate, which updates
            // the timestamp and triggers a re-render.
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                MPResourceWatcherSet *strongSelf = weakSelf;
                if (!strongSelf || ![strongSelf.watcherTokens[watchedPath] isEqual:token])
                    return;
                if (![[NSFileManager defaultManager] fileExistsAtPath:watchedPath])
                    return;
                if ([strongSelf addWatcherForPath:watchedPath])
                    [strongSelf.delegate resourceWatcherSet:strongSelf
                                      didDetectChangeAtPath:watchedPath];
            });
        }];
    weakWatcher = watcher;

    // Only store if watcher successfully started
    if (!watcher.isWatching)
        return NO;
    self.watchers[path] = watcher;
    return YES;
}

- (void)stopAll
{
    self.requestedPaths = [NSSet set];
    for (MPFileWatcher *watcher in self.watchers.allValues)
        [watcher stopWatching];
    [self.watchers removeAllObjects];
    [self.watcherTokens removeAllObjects];
}

@end
