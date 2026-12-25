# Luau tests

Build the place first, then run the tests individually from the repository root:

```sh
for test in tests/*.luau; do
    lune run "$test"
done
```

`tools/check_world.luau` additionally checks the baked world in the built place.
