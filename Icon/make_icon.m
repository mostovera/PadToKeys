// Draws the PadToKeys app icon at every size an .iconset needs: a white tile with a soft
// top-to-bottom shade and the 🎮 emoji on top. Icon/make_icon.sh turns it into AppIcon.icns.
//
// The emoji artwork belongs to Apple, so the icon is drawn on each Mac at build time
// (from the system emoji font) instead of being stored in the repository.
#import <Cocoa/Cocoa.h>

static NSColor *RGB(int hex) {
    return [NSColor colorWithSRGBRed:((hex >> 16) & 0xFF) / 255.0 green:((hex >> 8) & 0xFF) / 255.0
                                blue:(hex & 0xFF) / 255.0 alpha:1];
}

// Draws the icon on a 1024-unit canvas with y pointing down, scaled to `px` pixels.
static void DrawIcon(CGFloat px) {
    CGFloat k = px / 1024;
    CGContextRef cg = NSGraphicsContext.currentContext.CGContext;
    CGContextTranslateCTM(cg, 0, px);
    CGContextScaleCTM(cg, k, -k);
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:cg flipped:YES];

    // The standard macOS icon tile (824 of 1024), with a soft drop shadow.
    NSRect tile = NSMakeRect(100, 100, 824, 824);
    NSBezierPath *shape = [NSBezierPath bezierPathWithRoundedRect:tile xRadius:186 yRadius:186];
    [NSGraphicsContext saveGraphicsState];
    NSShadow *drop = [NSShadow new];
    drop.shadowOffset = NSMakeSize(0, -10 * k);
    drop.shadowBlurRadius = 22 * k;
    drop.shadowColor = [NSColor colorWithWhite:0 alpha:0.30];
    [drop set];
    [NSColor.whiteColor setFill];
    [shape fill];
    [NSGraphicsContext restoreGraphicsState];

    // White, shading very slightly towards the bottom so the tile has some volume.
    [NSGraphicsContext saveGraphicsState];
    [shape addClip];
    NSGradient *white = [[NSGradient alloc] initWithStartingColor:RGB(0xFFFFFF) endingColor:RGB(0xE8E9ED)];
    [white drawInRect:tile angle:90];   // flipped context: first colour at the top
    [NSGraphicsContext restoreGraphicsState];

    // Hairline edge, so the tile stays visible on white backgrounds.
    CGContextSaveGState(cg);
    CGContextAddPath(cg, [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(tile, 1.5, 1.5) xRadius:184.5 yRadius:184.5].CGPath);
    CGContextSetLineWidth(cg, 3);
    CGContextSetStrokeColorWithColor(cg, [NSColor colorWithWhite:0 alpha:0.08].CGColor);
    CGContextStrokePath(cg);
    CGContextRestoreGState(cg);

    // The emoji, with a small soft shadow.
    NSString *emoji = @"🎮";
    NSFont *font = [NSFont fontWithName:@"Apple Color Emoji" size:600] ?: [NSFont systemFontOfSize:600];
    NSDictionary *attrs = @{NSFontAttributeName: font};
    NSSize es = [emoji sizeWithAttributes:attrs];
    [NSGraphicsContext saveGraphicsState];
    NSShadow *dark = [NSShadow new];
    dark.shadowOffset = NSMakeSize(0, -12 * k);
    dark.shadowBlurRadius = 24 * k;
    dark.shadowColor = [NSColor colorWithWhite:0 alpha:0.25];
    [dark set];
    [emoji drawAtPoint:NSMakePoint(512 - es.width / 2, 505 - es.height / 2) withAttributes:attrs];
    [NSGraphicsContext restoreGraphicsState];

    [NSGraphicsContext restoreGraphicsState];
}

static BOOL WritePNG(CGFloat px, NSString *path) {
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
        pixelsWide:(NSInteger)px pixelsHigh:(NSInteger)px bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES
        isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    DrawIcon(px);
    [NSGraphicsContext restoreGraphicsState];
    return [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:path atomically:YES];
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc < 2) { fprintf(stderr, "usage: make_icon <out.iconset>\n"); return 2; }
        NSString *dir = @(argv[1]);
        [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
        for (NSNumber *n in @[@16, @32, @128, @256, @512]) {
            int s = n.intValue;
            if (!WritePNG(s, [dir stringByAppendingFormat:@"/icon_%dx%d.png", s, s]) ||
                !WritePNG(s * 2, [dir stringByAppendingFormat:@"/icon_%dx%d@2x.png", s, s])) return 1;
        }
        printf("wrote %s\n", argv[1]);
        return 0;
    }
}
