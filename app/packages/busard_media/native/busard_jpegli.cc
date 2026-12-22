#include <setjmp.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#include "lib/jpegli/encode.h"

#if defined(_WIN32)
#define BUSARD_EXPORT extern "C" __declspec(dllexport)
#else
#define BUSARD_EXPORT extern "C" __attribute__((visibility("default")))
#endif

namespace {

struct ErrorManager {
  jpeg_error_mgr pub;
  jmp_buf jump;
};

void OnError(j_common_ptr cinfo) {
  longjmp(reinterpret_cast<ErrorManager*>(cinfo->err)->jump, 1);
}

void OnMessage(j_common_ptr, int) {}

}

BUSARD_EXPORT int32_t busard_jpegli_encode(const uint8_t* rgba, int32_t width,
                                           int32_t height, int32_t quality,
                                           int32_t progressive,
                                           uint8_t** out_data,
                                           uint64_t* out_size) {
  if (rgba == nullptr || out_data == nullptr || out_size == nullptr ||
      width <= 0 || height <= 0 || width > 65535 || height > 65535 ||
      quality < 1 || quality > 100) {
    return 1;
  }
  *out_data = nullptr;
  *out_size = 0;

  jpeg_compress_struct cinfo;
  ErrorManager err;
  unsigned char* dest = nullptr;
  unsigned long dest_size = 0;

  cinfo.err = jpegli_std_error(&err.pub);
  err.pub.error_exit = OnError;
  err.pub.emit_message = OnMessage;
  if (setjmp(err.jump)) {
    jpegli_destroy_compress(&cinfo);
    free(dest);
    return 2;
  }
  jpegli_create_compress(&cinfo);
  jpegli_mem_dest(&cinfo, &dest, &dest_size);
  cinfo.image_width = static_cast<JDIMENSION>(width);
  cinfo.image_height = static_cast<JDIMENSION>(height);
  cinfo.input_components = 4;
  cinfo.in_color_space = JCS_EXT_RGBA;
  jpegli_set_defaults(&cinfo);
  cinfo.comp_info[0].h_samp_factor = 1;
  cinfo.comp_info[0].v_samp_factor = 1;
  jpegli_set_distance(&cinfo, jpegli_quality_to_distance(quality), TRUE);
  jpegli_enable_adaptive_quantization(&cinfo, TRUE);
  jpegli_set_progressive_level(&cinfo, progressive ? 2 : 0);
  cinfo.optimize_coding = TRUE;
  cinfo.write_JFIF_header = TRUE;
  cinfo.write_Adobe_marker = FALSE;
  jpegli_start_compress(&cinfo, TRUE);
  const size_t stride = static_cast<size_t>(width) * 4;
  while (cinfo.next_scanline < cinfo.image_height) {
    JSAMPROW row = const_cast<JSAMPROW>(rgba + cinfo.next_scanline * stride);
    jpegli_write_scanlines(&cinfo, &row, 1);
  }
  jpegli_finish_compress(&cinfo);
  jpegli_destroy_compress(&cinfo);
  *out_data = dest;
  *out_size = dest_size;
  return 0;
}

BUSARD_EXPORT void busard_jpegli_free(uint8_t* data) { free(data); }

BUSARD_EXPORT uint8_t* busard_jpegli_malloc(uint64_t size) {
  return static_cast<uint8_t*>(malloc(static_cast<size_t>(size)));
}
