#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

@protocol GPUStateQueries
- (NSDictionary *)getConsistentPerfStateMappingTable;
- (NSDictionary *)getConsistentPerfStateInfoAndReset:(BOOL)reset;
@end

static NSDictionary *SelectedNumericFields(NSDictionary *source, NSArray<NSString *> *keys) {
    NSMutableDictionary *selected = [NSMutableDictionary dictionary];
    for (NSString *key in keys) {
        id value = source[key];
        if ([value isKindOfClass:[NSNumber class]]) selected[key] = value;
    }
    return selected;
}

int main(void) {
    @autoreleasepool {
        id<MTLDevice> device = MTLCreateSystemDefaultDevice();
        if (!device || ![device respondsToSelector:@selector(getConsistentPerfStateMappingTable)] ||
            ![device respondsToSelector:@selector(getConsistentPerfStateInfoAndReset:)]) {
            fprintf(stderr, "Required read-only GPU query selectors unavailable\n");
            return 1;
        }
        @try {
            id<GPUStateQueries> queries = (id<GPUStateQueries>)device;
            NSDictionary *mapping = [queries getConsistentPerfStateMappingTable];
            NSDictionary *state = [queries getConsistentPerfStateInfoAndReset:NO];
            if (![mapping isKindOfClass:[NSDictionary class]] || ![state isKindOfClass:[NSDictionary class]]) {
                fprintf(stderr, "GPU query returned no dictionary; no setter was invoked\n");
                return 2;
            }
            NSDictionary *output = @{
                @"device_class": NSStringFromClass([(id)device class]),
                @"mapping": SelectedNumericFields(mapping, @[@"min_pstate", @"mid_pstate", @"max_pstate"]),
                @"state": SelectedNumericFields(state, @[@"is_enabled", @"was_consistent", @"level"]),
                @"reset_requested": @NO,
                @"setter_invoked": @NO
            };
            NSError *error = nil;
            NSData *json = [NSJSONSerialization dataWithJSONObject:output options:NSJSONWritingPrettyPrinted error:&error];
            if (!json) { fprintf(stderr, "Unable to serialize GPU query\n"); return 3; }
            fwrite(json.bytes, 1, json.length, stdout);
            fputc('\n', stdout);
        } @catch (NSException *exception) {
            fprintf(stderr, "GPU query exception: %s\n", exception.name.UTF8String);
            return 4;
        }
    }
    return 0;
}
