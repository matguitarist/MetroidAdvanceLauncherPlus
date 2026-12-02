import Foundation

extension BuildRecipe {
    /// Picture effects (S-047): gbarecomp draws with SDL2's Metal renderer and has no shader loader. This
    /// adds metal_effect.mm (our own, MIT), which compiles a ShaderKit effect named by
    /// GBARECOMP_METAL_EFFECT when the game starts and draws each frame through it, with
    /// GBARECOMP_METAL_EFFECT_PARAMS as its values. Without the variable, or when the effect fails, the
    /// game draws its picture as before.
    static let metalEffects = #"""
diff --git a/gbarecomp/CMakeLists.txt b/gbarecomp/CMakeLists.txt
index de7a7b2..871c752 100644
--- a/gbarecomp/CMakeLists.txt
+++ b/gbarecomp/CMakeLists.txt
@@ -622,6 +622,14 @@ else()
 endif()
 
 target_sources(gbarecomp_runtime PRIVATE src/runtime/hd_gpu_renderer.cpp)
+# Metroid Advance Launcher Plus: ShaderKit Metal effects over the game's picture (GBARECOMP_METAL_EFFECT).
+if(APPLE AND NOT GBARECOMP_WEB_HOST AND GBARECOMP_SDL2_OK)
+    enable_language(OBJCXX)
+    target_sources(gbarecomp_runtime PRIVATE src/runtime/metal_effect.mm)
+    set_source_files_properties(src/runtime/metal_effect.mm PROPERTIES COMPILE_OPTIONS "-fobjc-arc")
+    target_compile_definitions(gbarecomp_runtime PRIVATE GBARECOMP_METAL_EFFECTS=1)
+    target_link_libraries(gbarecomp_runtime PUBLIC "-framework Metal" "-framework QuartzCore" "-framework Foundation")
+endif()
 
 if(GBARECOMP_RUNTIME_UI_ROOT AND
    EXISTS "${GBARECOMP_RUNTIME_UI_ROOT}/src/recomp_runtime_ui.h")
diff --git a/gbarecomp/src/runtime/host_window.cpp b/gbarecomp/src/runtime/host_window.cpp
index ea6455e..9b45f7e 100644
--- a/gbarecomp/src/runtime/host_window.cpp
+++ b/gbarecomp/src/runtime/host_window.cpp
@@ -40,6 +40,9 @@
 
 #include <SDL.h>
 #include <retro_presentation/sdl2.h>
+#if defined(GBARECOMP_METAL_EFFECTS)
+#include "metal_effect.h"
+#endif
 #include "stereo_audio_stream.h"
 
 #if defined(GBARECOMP_RUNTIME_UI)
@@ -363,6 +366,11 @@ struct Backend {
     std::shared_ptr<const gba::GbaNativeDrawFrame> native_frame;
 #endif
     SDL_Texture* resident_frame = nullptr;
+#if defined(GBARECOMP_METAL_EFFECTS)
+    // A ShaderKit effect from GBARECOMP_METAL_EFFECT, made for this renderer on the first frame.
+    MetalEffect* metal_effect = nullptr;
+    SDL_Renderer* metal_effect_renderer = nullptr;
+#endif
     Uint32        texture_format = SDL_PIXELFORMAT_RGB24;
     std::vector<uint32_t> packed_upload;
     std::vector<uint8_t> presentation_upload;
@@ -2524,6 +2532,10 @@ void HostWindow::close() {
     if (g_haptic_window == this) g_haptic_window = nullptr;
 #if defined(GBARECOMP_RUNTIME_UI)
     runtime_imgui_shutdown(b);
+#endif
+#if defined(GBARECOMP_METAL_EFFECTS)
+    metal_effect_destroy(b->metal_effect);
+    b->metal_effect = nullptr;
 #endif
     rp_sdl2_reset_sharp(b->presentation);
     b->hd_gpu.reset();
@@ -2687,6 +2699,9 @@ void HostWindow::present(const uint8_t* rgb888, unsigned sampled_w, unsigned sam
         }
     }
 #endif
+    const void* effect_pixels = nullptr;
+    int effect_w = 0, effect_h = 0;
+    Uint32 effect_format = 0;
     if (!frame_texture) {
         int texture_w = 0, texture_h = 0;
         if (!rp_sdl2_prepare_source(b->presentation, sampled_w, sampled_h, 1,
@@ -2717,6 +2732,8 @@ void HostWindow::present(const uint8_t* rgb888, unsigned sampled_w, unsigned sam
             lut.map_packed8888(rgb888, b->packed_upload.data(), texture_w, texture_h,
                 b->texture_format == SDL_PIXELFORMAT_ABGR8888);
             rp_sdl2_upload(b->presentation, b->packed_upload.data(), texture_w * 4);
+            effect_pixels = b->packed_upload.data();
+            effect_format = b->texture_format;
         } else {
             if (b->color_lut && !b->color_lut->is_passthrough()) {
                 b->graded_fb.resize(size_t(texture_w) * texture_h * 3);
@@ -2724,7 +2741,11 @@ void HostWindow::present(const uint8_t* rgb888, unsigned sampled_w, unsigned sam
                 rgb888 = b->graded_fb.data();
             }
             rp_sdl2_upload(b->presentation, rgb888, texture_w * 3);
+            effect_pixels = rgb888;
+            effect_format = SDL_PIXELFORMAT_RGB24;
         }
+        effect_w = texture_w;
+        effect_h = texture_h;
         frame_texture = b->texture;
     } else note_present_for_health(b);
 #if defined(__ANDROID__)
@@ -2805,7 +2826,26 @@ void HostWindow::present(const uint8_t* rgb888, unsigned sampled_w, unsigned sam
     const SDL_Rect destination{layout.x, layout.y, layout.width, layout.height};
     SDL_RenderCopy(b->renderer, frame_texture, nullptr, &destination);
 #else
-    if (!b->expanded_view && !b->resize_driven_view && !b->integer_scale) {
+#if defined(GBARECOMP_METAL_EFFECTS)
+    if (b->metal_effect_renderer != b->renderer) {
+        metal_effect_destroy(b->metal_effect);
+        b->metal_effect = nullptr;
+        b->metal_effect_renderer = b->renderer;
+        const char* effect_path = std::getenv("GBARECOMP_METAL_EFFECT");
+        if (effect_path && *effect_path)
+            b->metal_effect = metal_effect_create(b->renderer, effect_path,
+                                                  std::getenv("GBARECOMP_METAL_EFFECT_PARAMS"));
+    }
+    const bool effect_drawn = b->metal_effect && effect_pixels &&
+        metal_effect_draw(b->metal_effect, b->renderer, effect_pixels, effect_w, effect_h,
+                          effect_format, layout.x, layout.y, layout.width, layout.height);
+#else
+    const bool effect_drawn = false;
+    (void)effect_pixels; (void)effect_w; (void)effect_h; (void)effect_format;
+#endif
+    if (effect_drawn) {
+        // The effect drew the picture.
+    } else if (!b->expanded_view && !b->resize_driven_view && !b->integer_scale) {
         SDL_RenderCopy(b->renderer, frame_texture, nullptr, nullptr);
     } else {
         if (layout.width > 0 && layout.height > 0) {
diff --git a/gbarecomp/src/runtime/metal_effect.h b/gbarecomp/src/runtime/metal_effect.h
new file mode 100644
index 0000000..341b961
--- /dev/null
+++ b/gbarecomp/src/runtime/metal_effect.h
@@ -0,0 +1,24 @@
+// metal_effect.h — draws the game's picture through a ShaderKit Metal effect.
+// Written by Metroid Advance Launcher Plus (MIT). The effect is Metal Shading Language source that
+// follows ShaderKit's contract: vertex sk_vertex, fragment sk_fragment, the picture in texture 0 and
+// SKUniforms in fragment buffer 4. It is compiled when the game starts; any failure is logged and the
+// game draws its picture the usual way.
+#ifndef GBARECOMP_METAL_EFFECT_H
+#define GBARECOMP_METAL_EFFECT_H
+
+#include <SDL.h>
+
+struct MetalEffect;
+
+// Loads the effect at path for this Metal renderer; params is "0.5,1,0.3" in the effect's order.
+// Returns nullptr (and logs why) when the renderer isn't Metal or the effect doesn't compile.
+MetalEffect* metal_effect_create(SDL_Renderer* renderer, const char* path, const char* params);
+
+// Draws the picture (RGB24, ARGB8888 or ABGR8888 pixels, tightly packed) into the rectangle, in the
+// renderer's output pixels. Returns false when it drew nothing, so the caller draws it instead.
+bool metal_effect_draw(MetalEffect* effect, SDL_Renderer* renderer, const void* pixels, int width,
+                       int height, Uint32 format, int x, int y, int w, int h);
+
+void metal_effect_destroy(MetalEffect* effect);
+
+#endif
diff --git a/gbarecomp/src/runtime/metal_effect.mm b/gbarecomp/src/runtime/metal_effect.mm
new file mode 100644
index 0000000..71105f0
--- /dev/null
+++ b/gbarecomp/src/runtime/metal_effect.mm
@@ -0,0 +1,169 @@
+// metal_effect.mm — see metal_effect.h. Written by Metroid Advance Launcher Plus (MIT).
+#import <Foundation/Foundation.h>
+#import <Metal/Metal.h>
+#import <QuartzCore/CAMetalLayer.h>
+
+#include "metal_effect.h"
+
+#include <algorithm>
+#include <cstdio>
+#include <cstdlib>
+#include <cstring>
+#include <vector>
+
+namespace {
+// Matches ShaderKit's SKUniforms (float2, float2, float[8], uint, float: 56 bytes).
+struct Uniforms {
+    float source_size[2];
+    float output_size[2];
+    float params[8];
+    uint32_t frame;
+    float time;
+};
+static_assert(sizeof(Uniforms) == 56, "SKUniforms layout");
+constexpr int kTextures = 3;  // the GPU may still read the last frame while we upload the next
+}  // namespace
+
+struct MetalEffect {
+    id<MTLDevice> device = nil;
+    id<MTLRenderPipelineState> pipeline = nil;
+    MTLPixelFormat target_format = MTLPixelFormatInvalid;
+    id<MTLTexture> textures[kTextures] = {nil, nil, nil};
+    MTLPixelFormat texture_format = MTLPixelFormatInvalid;
+    int texture_w = 0, texture_h = 0, next = 0;
+    std::vector<uint8_t> rgba;
+    float params[8] = {0, 0, 0, 0, 0, 0, 0, 0};
+    uint32_t frame = 0;
+    double start = 0;
+};
+
+static void log_line(const char* what, NSString* detail) {
+    std::fprintf(stderr, "metal_effect: %s%s%s\n", what, detail ? ": " : "",
+                 detail ? detail.UTF8String : "");
+    std::fflush(stderr);
+}
+
+MetalEffect* metal_effect_create(SDL_Renderer* renderer, const char* path, const char* params) {
+    @autoreleasepool {
+        CAMetalLayer* layer = (__bridge CAMetalLayer*)SDL_RenderGetMetalLayer(renderer);
+        if (!layer || !layer.device) {
+            log_line("off, the renderer isn't Metal", nil);
+            return nullptr;
+        }
+        NSError* error = nil;
+        NSString* source = [NSString stringWithContentsOfFile:@(path) encoding:NSUTF8StringEncoding
+                                                        error:&error];
+        if (!source) {
+            log_line("off, can't read the effect", error.localizedDescription);
+            return nullptr;
+        }
+        MTLCompileOptions* options = [MTLCompileOptions new];
+        id<MTLLibrary> library = [layer.device newLibraryWithSource:source options:options error:&error];
+        id<MTLFunction> vertex = [library newFunctionWithName:@"sk_vertex"];
+        id<MTLFunction> fragment = [library newFunctionWithName:@"sk_fragment"];
+        if (!vertex || !fragment) {
+            log_line("off, the effect doesn't compile", error.localizedDescription);
+            return nullptr;
+        }
+        MTLRenderPipelineDescriptor* desc = [MTLRenderPipelineDescriptor new];
+        desc.vertexFunction = vertex;
+        desc.fragmentFunction = fragment;
+        desc.colorAttachments[0].pixelFormat = layer.pixelFormat;
+        id<MTLRenderPipelineState> pipeline = [layer.device newRenderPipelineStateWithDescriptor:desc
+                                                                                           error:&error];
+        if (!pipeline) {
+            log_line("off, no pipeline", error.localizedDescription);
+            return nullptr;
+        }
+        auto* effect = new MetalEffect;
+        effect->device = layer.device;
+        effect->pipeline = pipeline;
+        effect->target_format = layer.pixelFormat;
+        effect->start = CACurrentMediaTime();
+        int count = 0;
+        for (const char* p = params; p && *p && count < 8;) {
+            char* end = nullptr;
+            const float value = std::strtof(p, &end);
+            if (end == p) break;
+            effect->params[count++] = value;
+            p = (*end == ',') ? end + 1 : end;
+        }
+        std::fprintf(stderr, "metal_effect: on, %s with %d parameters\n", path, count);
+        std::fflush(stderr);
+        return effect;
+    }
+}
+
+bool metal_effect_draw(MetalEffect* e, SDL_Renderer* renderer, const void* pixels, int width,
+                       int height, Uint32 format, int x, int y, int w, int h) {
+    if (!e || !pixels || width <= 0 || height <= 0 || w <= 0 || h <= 0) return false;
+    @autoreleasepool {
+        CAMetalLayer* layer = (__bridge CAMetalLayer*)SDL_RenderGetMetalLayer(renderer);
+        if (!layer || layer.device != e->device || layer.pixelFormat != e->target_format) return false;
+
+        MTLPixelFormat texture_format = MTLPixelFormatRGBA8Unorm;
+        const void* upload = pixels;
+        if (format == SDL_PIXELFORMAT_ARGB8888) {
+            texture_format = MTLPixelFormatBGRA8Unorm;  // bytes B, G, R, A on a little-endian Mac
+        } else if (format != SDL_PIXELFORMAT_ABGR8888) {
+            if (format != SDL_PIXELFORMAT_RGB24) return false;
+            e->rgba.resize(size_t(width) * height * 4);
+            const auto* in = static_cast<const uint8_t*>(pixels);
+            for (size_t i = 0, n = size_t(width) * height; i < n; ++i) {
+                e->rgba[i * 4] = in[i * 3];
+                e->rgba[i * 4 + 1] = in[i * 3 + 1];
+                e->rgba[i * 4 + 2] = in[i * 3 + 2];
+                e->rgba[i * 4 + 3] = 255;
+            }
+            upload = e->rgba.data();
+        }
+        if (width != e->texture_w || height != e->texture_h || texture_format != e->texture_format) {
+            MTLTextureDescriptor* d = [MTLTextureDescriptor
+                texture2DDescriptorWithPixelFormat:texture_format width:NSUInteger(width)
+                                            height:NSUInteger(height) mipmapped:NO];
+            d.usage = MTLTextureUsageShaderRead;
+            d.storageMode = MTLStorageModeShared;
+            for (auto& t : e->textures) t = [e->device newTextureWithDescriptor:d];
+            if (!e->textures[0]) return false;
+            e->texture_w = width;
+            e->texture_h = height;
+            e->texture_format = texture_format;
+        }
+        id<MTLTexture> texture = e->textures[e->next];
+        e->next = (e->next + 1) % kTextures;
+        [texture replaceRegion:MTLRegionMake2D(0, 0, NSUInteger(width), NSUInteger(height))
+                   mipmapLevel:0 withBytes:upload bytesPerRow:NSUInteger(width) * 4];
+
+        // SDL hands over its own encoder (after flushing what it queued, the clear included) and
+        // sets its pipeline, viewport and scissor again before its next draw.
+        id<MTLRenderCommandEncoder> encoder =
+            (__bridge id<MTLRenderCommandEncoder>)SDL_RenderGetMetalCommandEncoder(renderer);
+        if (!encoder) return false;
+
+        const CGSize drawable = layer.drawableSize;
+        const int left = std::max(0, x), top = std::max(0, y);
+        const int right = std::min(int(drawable.width), x + w);
+        const int bottom = std::min(int(drawable.height), y + h);
+        if (right <= left || bottom <= top) return false;
+
+        Uniforms u{};
+        u.source_size[0] = float(width);
+        u.source_size[1] = float(height);
+        u.output_size[0] = float(w);
+        u.output_size[1] = float(h);
+        std::memcpy(u.params, e->params, sizeof u.params);
+        u.frame = e->frame++;
+        u.time = float(CACurrentMediaTime() - e->start);
+
+        [encoder setRenderPipelineState:e->pipeline];
+        [encoder setViewport:(MTLViewport){double(x), double(y), double(w), double(h), 0.0, 1.0}];
+        [encoder setScissorRect:(MTLScissorRect){NSUInteger(left), NSUInteger(top),
+                                                 NSUInteger(right - left), NSUInteger(bottom - top)}];
+        [encoder setFragmentTexture:texture atIndex:0];
+        [encoder setFragmentBytes:&u length:sizeof u atIndex:4];
+        [encoder drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
+        return true;
+    }
+}
+
+void metal_effect_destroy(MetalEffect* effect) { delete effect; }

"""#

    /// Builds from recipes before 2026.12.02.3 have no picture effects.
    public static func hasMetalEffects(version: String) -> Bool {
        !["2026.12.02", "2026.12.02.2"].contains(version)
    }
}
