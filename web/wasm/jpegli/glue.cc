#include <stdint.h>
#include <stdlib.h>

#include <vector>

#include "lib/jpegli/encode.h"

namespace {

[[noreturn]] void TrapOnError(j_common_ptr) { __builtin_trap(); }

void Silent(j_common_ptr, int) {}

void SilentOutput(j_common_ptr) {}

}  // namespace

extern "C" {

// Errors trap instead of longjmp so that no setjmp runtime is linked; the
// worker drops the instance after a trap and instantiates a fresh one.
__attribute__((used, visibility("default"))) uint8_t* jpegli_encode(
    const uint8_t* pixels, int width, int height, int channels, int quality,
    int progressive, uint32_t* out_len) {
  *out_len = 0;
  if (width < 1 || height < 1 || width > 65535 || height > 65535) return nullptr;
  if (channels != 3 && channels != 4) return nullptr;
  if (quality < 1 || quality > 100) return nullptr;

  jpeg_error_mgr err;
  jpeg_compress_struct cinfo;
  cinfo.err = jpegli_std_error(&err);
  err.error_exit = TrapOnError;
  err.emit_message = Silent;
  err.output_message = SilentOutput;
  jpegli_create_compress(&cinfo);

  unsigned char* buffer = nullptr;
  unsigned long size = 0;
  jpegli_mem_dest(&cinfo, &buffer, &size);

  cinfo.image_width = static_cast<JDIMENSION>(width);
  cinfo.image_height = static_cast<JDIMENSION>(height);
  cinfo.input_components = channels;
  cinfo.in_color_space = channels == 4 ? JCS_EXT_RGBA : JCS_RGB;
  jpegli_set_defaults(&cinfo);
  cinfo.comp_info[0].h_samp_factor = 1;
  cinfo.comp_info[0].v_samp_factor = 1;
  jpegli_set_distance(&cinfo, jpegli_quality_to_distance(quality), TRUE);
  jpegli_set_progressive_level(&cinfo, progressive ? 2 : 0);
  cinfo.write_JFIF_header = TRUE;
  cinfo.optimize_coding = TRUE;

  jpegli_start_compress(&cinfo, TRUE);
  const size_t stride = static_cast<size_t>(width) * channels;
  std::vector<JSAMPROW> rows(static_cast<size_t>(height));
  for (int y = 0; y < height; ++y) {
    rows[y] = const_cast<JSAMPROW>(pixels + stride * y);
  }
  jpegli_write_scanlines(&cinfo, rows.data(), cinfo.image_height);
  jpegli_finish_compress(&cinfo);
  jpegli_destroy_compress(&cinfo);

  *out_len = static_cast<uint32_t>(size);
  return buffer;
}

}  // extern "C"
