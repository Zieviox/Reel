package tests

import "core:os"
import "core:testing"
import store "../store"

// The pack's zip: what zip_build writes, zip_parse reads back; names that
// leave the folder are refused.
@(test)
zip_round_test :: proc(t: ^testing.T) {
	files := []store.Pack_File{{"project.reel", transmute([]u8)string("# Reel\n")}, {"media/1-sky.png", {1, 2, 3, 0, 255}}}
	data := store.zip_build(files)
	_ = os.write_entire_file("/tmp/reel-zip-test.zip", data)
	back, ok := store.zip_parse(data)
	testing.expect(t, ok, "parses")
	testing.expect_value(t, len(back), 2)
	testing.expect_value(t, back[1].name, "media/1-sky.png")
	testing.expect_value(t, string(back[0].data), "# Reel\n")
	bad := store.zip_build({{"../x", {1}}})
	_, bad_ok := store.zip_parse(bad)
	testing.expect(t, !bad_ok, "refuses ..")
}
