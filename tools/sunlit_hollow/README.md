# Sunlit Hollow art

The game reads the checked-in art in `levels/act_i/sunlit_hollow/`.
Python is only needed to change the generated art. Run these tools from
the project root with Python 3.12, NumPy and Pillow.

```sh
python tools/sunlit_hollow/generate_surfaces.py
python tools/sunlit_hollow/grow_moss.py
```

The first tool generates fourteen seamless 2048-pixel maps from seeded
fields, bark ridges, individual leaves, twigs and straw. It takes no
image inputs. Use `--output` to preview a set in another directory.
The suffixes B, N and ORM indicate base colour, normal and packed
occlusion, roughness and metallic channels.

The second tool constructs the split stone and its moss, the soil and
trail patches, and seven collars of moss fitted to the original oak
meshes in `heartwood/`. It rewrites `moss/ledge.meshbin` and the eleven
`.bin` files beside it. The separate `Velvet.png` noise tile supplies
fine relief. The folded grass, sedges, leaf sprays, ferns and shrubs
are built in Godot from curves and blade profiles.

Keep the PNG import mode set to Keep File. The ride prepares the
woodland in stages and reads these bytes on a worker. The export filters
also include the binary meshes, moss buffers and shader snippets read
through FileAccess. After changing the art, check the view from the
bedroom, approach the log from both sides and check the crossing again
in a game pack with no source files beside it.
