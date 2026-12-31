#include <stddef.h>
#include <stdint.h>

// What the theme draws, over the words of the panel: cups of coffee, bags of blood or eyes.
//
// `v` is whether they stay still, whether to spare the battery, which theme it is, 1 to 3 in the order of
// `app/liquid.blood`, and its colour as 0xrrggbb. Then for each of them its middle, its size, what is left from 0 to 1,
// how much there is around it, from 0 for nothing to 2 for everything, and one more number: where the handle of the cup
// points, as an angle that goes down from the right, or how high the hook of the bag begins.
// `key` tells which tool it is about: they are filled again when it changes.
//
// 0 when this Mac cannot draw them. Nothing in `v` takes them away.
uint32_t ichor_scene(const float *v, size_t n, const uint8_t *key, size_t key_n);

// Gets ready aside, for when the panel opens.
void ichor_scene_ready(void);

// One picture of them, as they are after a while: red, green, blue and alpha, `wide` times `high`, two pixels for a point.
uint32_t ichor_still(const float *v, size_t n, uint32_t wide, uint32_t high, uint8_t *out, size_t out_n);
