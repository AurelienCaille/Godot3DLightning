# /!\ WIP Update to Godot 4
Godot 3 version for this addon will be deprecated, you can still use the Godot3(old) branch but it will no getting any update in the future

# Godot3DLightning

Godot 3D Lightning is an addon to create 3D VFX with lightning effect


https://user-images.githubusercontent.com/22189681/182612998-18a060fb-2f7f-4aaf-b5f2-1fd12386c5e6.mp4




# Generators (WIP)

Generator provide various VFX effects

### Branched lightning

`Lightning3DBranched` caches `cached_variations` complete trunk and branch
paths and cycles through them at the selected update interval. Changing the
endpoints or generation settings rebuilds the cache on the next update.
`set_origin_from_global()` and `set_end_from_global()` accept world positions;
`origin` and `end` are local to the generator.

Each `Lightning3D` uses one RenderingServer instance and a reusable mesh,
regardless of its segment count. Plane mode builds a separate quad for each
segment (up to `max_segments`); curved mode samples `n_points` along the path.
Instances are freed when their nodes leave the scene tree.

## Bolt

Bolt uses raycast to have "physic" collision with lightning

https://user-images.githubusercontent.com/22189681/182611816-4cf06ce1-652c-4e83-a3dc-c346b2d393d2.mp4




# Contributors
<a href="https://github.com/AurelienCaille/Godot3DLightning/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=AurelienCaille/Godot3DLightning" />
</a>

Made with [contrib.rocks](https://contrib.rocks).
