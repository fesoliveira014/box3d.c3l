module b3;

struct CastCollector @private {
    CastHit[] buffer;
    usz count;
}

struct OverlapCollector @private {
    ShapeId[] buffer;
    usz count;
}

<*
 Fires a ray into the world and reports the closest shape it struck.

 The ray runs from origin to origin + translation, so the returned fraction multiplies
 translation, not a normalised direction. Initial overlap is ignored: a ray starting inside a
 shape does not report that shape. world_cast_ray() with a callback is the general form.

 @param filter : `obtained from default_query_filter(); an unmodified filter considers every shape`
 @return `the closest hit`
 @return? NO_HIT : `the ray struck nothing`
*>
fn RayResult? world_cast_ray_closest(WorldId world, Pos origin, Vec3 translation, QueryFilter filter) {
    RayResult result = world_cast_ray_closest_raw(
      world_id: world,
      origin: origin,
      translation: translation,
      filter: filter,
    );
    if (!result.hit) return NO_HIT~;
    return result;
}

<*
 Fires a ray at this shape alone, skipping the broad phase, against the shape's current transform.

 @return `the hit`
 @return? NO_HIT : `the ray missed the shape`
*>
fn WorldCastOutput? shape_ray_cast(ShapeId shape, Pos origin, Vec3 translation) {
    WorldCastOutput result = shape_ray_cast_raw(shape, origin, translation);
    if (!result.hit) return NO_HIT~;
    return result;
}

<*
 Fires a ray at this body alone using a transform the caller supplies, which need not be the
 body's current one — passing a future transform is how a cast against a predicted pose is done.

 A max_fraction above 1 is refused: a mesh or height field shape on this body would answer a miss
 as a hit at exactly 1 — see ray_cast_mesh.

 @param max_fraction : `the portion of translation to consider, which must not exceed 1`
 @return `the closest hit on this body`
 @return? NO_HIT : `the ray missed it`
 @return? INVALID_DEFINITION : `max_fraction is above 1`
*>
fn BodyCastResult? body_cast_ray(BodyId body,
  Pos origin,
  Vec3 translation,
  QueryFilter filter,
  float max_fraction,
  WorldTransform body_transform,
) {
    if (max_fraction > 1.0f) return INVALID_DEFINITION~;
    BodyCastResult result = body_cast_ray_raw(
      body_id: body,
      origin: origin,
      translation: translation,
      filter: filter,
      max_fraction: max_fraction,
      body_transform: body_transform,
    );
    if (!result.hit) return NO_HIT~;
    return result;
}

<*
 Sweeps a convex proxy at this body alone using a transform the caller supplies. The proxy's
 points are borrowed for the duration of the call and its count must not exceed
 MAX_SHAPE_CAST_POINTS. The reported fraction carries the closing slop world_cast_shape derives
 from the two radii, so an exact geometric expectation will not match. A max_fraction above 1 is
 refused for the reason body_cast_ray gives.

 @param can_encroach : `allows the cast to start touching; takes effect only past two and three
   quarter linear slops of radius between the proxy and the shape`
 @return `the closest hit on this body`
 @return? NO_HIT : `the sweep missed it`
 @return? INVALID_DEFINITION : `max_fraction is above 1`
*>
fn BodyCastResult? body_cast_shape(BodyId body,
  Pos origin,
  ShapeProxy* proxy,
  Vec3 translation,
  QueryFilter filter,
  float max_fraction,
  bool can_encroach,
  WorldTransform body_transform,
) {
    if (max_fraction > 1.0f) return INVALID_DEFINITION~;
    BodyCastResult result = body_cast_shape_raw(
      body_id: body,
      origin: origin,
      proxy: proxy,
      translation: translation,
      filter: filter,
      max_fraction: max_fraction,
      can_encroach: can_encroach,
      body_transform: body_transform,
    );
    if (!result.hit) return NO_HIT~;
    return result;
}

<*
 The point on this body nearest a world target, with the distance to it.

 box3d computes this with shape radii excluded, so for a sphere or a capsule the point lies on the
 centre line and the distance is larger than the gap to the surface by the radius. Only spheres,
 capsules and hulls are considered; a body carrying none of them reports its own origin at the
 largest finite float distance, not at zero. A body whose world is locked reports the zero vector
 at a distance of zero.
*>
fn ClosestPoint BodyId.closest_point(self, Vec3 target) {
    Vec3 point;
    float distance = body_closest_point_raw(self, &point, target);
    return { .point = point, .distance = distance };
}

<*
 Fires a ray into the world and collects every shape along it into the caller's buffer, in no
 particular order — the ray is not clipped, so a shape behind another is still reported.

 The buffer is the only limit: once it is full the cast ends, so a result as long as the buffer
 means there may have been more. Nothing is allocated and the returned slice points into the
 buffer, so it lives exactly as long as the buffer does.

 @return `the prefix of buffer that was filled`
*>
fn CastHit[] world_cast_ray_all(WorldId world,
  Pos origin,
  Vec3 translation,
  QueryFilter filter,
  CastHit[] buffer,
) {
    CastCollector collector = { .buffer = buffer, .count = 0 };
    world_cast_ray(world, origin: origin,
      translation: translation,
      filter: filter,
      fcn: &collect_cast_hit,
      context: &collector,);
    return buffer[:collector.count];
}

<*
 Sweeps a convex proxy through the world and collects every shape it reaches into the caller's
 buffer. The proxy's points are borrowed for the call and its count must not exceed
 MAX_SHAPE_CAST_POINTS. Buffer behaviour matches world_cast_ray_all; reported fractions carry the
 closing slop world_cast_shape derives from the two radii.

 @return `the prefix of buffer that was filled`
*>
fn CastHit[] world_cast_shape_all(WorldId world,
  Pos origin,
  ShapeProxy* proxy,
  Vec3 translation,
  QueryFilter filter,
  CastHit[] buffer,
) {
    CastCollector collector = { .buffer = buffer, .count = 0 };
    world_cast_shape(world, origin: origin,
      proxy: proxy,
      translation: translation,
      filter: filter,
      fcn: &collect_cast_hit,
      context: &collector,);
    return buffer[:collector.count];
}

<*
 Collects the shapes whose broad-phase bounds overlap the given box. This is the broad-phase test,
 so a reported shape may not truly intersect the box. Buffer behaviour matches world_cast_ray_all.

 @return `the prefix of buffer that was filled`
*>
fn ShapeId[] world_overlap_aabb_all(WorldId world, Aabb aabb, QueryFilter filter, ShapeId[] buffer) {
    OverlapCollector collector = { .buffer = buffer, .count = 0 };
    world_overlap_aabb(world, aabb: aabb,
      filter: filter,
      fcn: &collect_overlap,
      context: &collector,);
    return buffer[:collector.count];
}

<*
 Collects the shapes that overlap a convex proxy placed at origin. The proxy's points are borrowed
 for the call and its count must not exceed MAX_SHAPE_CAST_POINTS. Buffer behaviour matches
 world_cast_ray_all.

 @return `the prefix of buffer that was filled`
*>
fn ShapeId[] world_overlap_shape_all(WorldId world,
  Pos origin,
  ShapeProxy* proxy,
  QueryFilter filter,
  ShapeId[] buffer,
) {
    OverlapCollector collector = { .buffer = buffer, .count = 0 };
    world_overlap_shape(world, origin: origin,
      proxy: proxy,
      filter: filter,
      fcn: &collect_overlap,
      context: &collector,);
    return buffer[:collector.count];
}

<*
 The contact manifolds behind this contact.

 The slice borrows box3d's own memory: the next world_step() recomputes it and destroying the world
 frees it, so anything that must outlive either is copied out. The durable handle is the contact
 id, which fetches the geometry again through ContactId.data().
*>
fn Manifold[] ContactData.contact_manifolds(self) {
    return self.manifolds[:self.manifold_count];
}

<*
 The valid contact points of this manifold — the first point_count of its four slots.

 The slice points into the manifold it was called on and lives exactly as long as that manifold
 does, so iterating with `foreach (&m : contact.contact_manifolds())` borrows box3d's own manifold
 rather than a copy that dies at the next iteration.

 @return `the points that carry contact geometry, between none and MAX_MANIFOLD_POINTS of them`
*>
fn ManifoldPoint[] Manifold.contact_points(&self) {
    return self.points[:self.point_count];
}

<*
 Writes this body's touching contacts into the caller's buffer.

 Only touching contacts are reported, which is why contact_capacity() is an upper bound rather
 than a count. Nothing is allocated: the returned slice is the filled prefix of the buffer, and a
 result as long as the buffer means there may have been more. Each ContactData carries manifolds
 that borrow live state — see ContactData.contact_manifolds().

 @return `the prefix of buffer that was filled`
*>
fn ContactData[] BodyId.contact_data(self, ContactData[] buffer) {
    int written = body_contact_data_raw(self, buffer.ptr, (int)buffer.len);
    return buffer[:written];
}

<*
 Writes the touching contacts involving this shape into the caller's buffer. This shape is
 shape_id_a or shape_id_b on every contact reported. A sensor reports none. Buffer behaviour
 matches BodyId.contact_data().

 @return `the prefix of buffer that was filled`
*>
fn ContactData[] ShapeId.contact_data(self, ContactData[] buffer) {
    int written = shape_contact_data_raw(self, buffer.ptr, (int)buffer.len);
    return buffer[:written];
}

<*
 Writes this body's shapes into the caller's buffer. shape_count() is exact, so a buffer that long
 is never truncated.

 @return `the prefix of buffer that was filled`
*>
fn ShapeId[] BodyId.shapes(self, ShapeId[] buffer) {
    int written = body_shapes_raw(self, buffer.ptr, (int)buffer.len);
    return buffer[:written];
}

<*
 Writes the shapes currently overlapping this sensor into the caller's buffer. A shape that is not
 a sensor fills nothing, and so does any shape while the world is locked. An overlap may name a
 shape that has since been destroyed, so ShapeId.is_valid() is the check before using one.

 @return `the prefix of buffer that was filled`
*>
fn ShapeId[] ShapeId.sensor_data(self, ShapeId[] buffer) {
    int written = shape_sensor_data_raw(self, buffer.ptr, (int)buffer.len);
    return buffer[:written];
}

fn float collect_cast_hit(
  ShapeId shape_id,
  Pos point,
  Vec3 normal,
  float fraction,
  ulong user_material_id,
  int triangle_index,
  int child_index,
  void* context,
) @private {
    CastCollector* collector = (CastCollector*)context;
    if (collector.count >= collector.buffer.len) return 0.0f;

    collector.buffer[collector.count] = {
      .shape_id = shape_id,
      .point = point,
      .normal = normal,
      .fraction = fraction,
      .user_material_id = user_material_id,
      .triangle_index = triangle_index,
      .child_index = child_index,
    };
    collector.count++;

    return collector.count < collector.buffer.len ? 1.0f : 0.0f;
}

fn bool collect_overlap(ShapeId shape_id, void* context) @private {
    OverlapCollector* collector = (OverlapCollector*)context;
    if (collector.count >= collector.buffer.len) return false;

    collector.buffer[collector.count] = shape_id;
    collector.count++;

    return collector.count < collector.buffer.len;
}

<*
 Queries static bodies only. May run alongside a step if the static scene stays unchanged.
 @return? INVALID_DEFINITION : `missing callback`
*>
fn TreeStats? world_overlap_aabb_static(
  WorldId world,
  Aabb aabb,
  QueryFilter filter,
  OverlapResultFn fcn,
  void* context,
) {
    if (fcn == null) return INVALID_DEFINITION~;
    return world_overlap_aabb_static_raw(
        world: world,
        aabb: aabb,
        filter: filter,
        fcn: fcn,
        context: context,
    );
}

<*
 Queries static bodies only. May run alongside a step if the static scene stays unchanged.
 @param [&in] proxy
 @return? check_shape_proxy!
 @return? INVALID_DEFINITION : `missing callback or proxy`
*>
fn TreeStats? world_overlap_shape_static(
  WorldId world,
  Pos origin,
  ShapeProxy* proxy,
  QueryFilter filter,
  OverlapResultFn fcn,
  void* context,
) {
    if (fcn == null) return INVALID_DEFINITION~;
    if (proxy == null) return INVALID_DEFINITION~;
    check_shape_proxy(*proxy)!;
    return world_overlap_shape_static_raw(
        world: world,
        origin: origin,
        proxy: proxy,
        filter: filter,
        fcn: fcn,
        context: context,
    );
}

<*
 Queries static bodies only. May run alongside a step if the static scene stays unchanged.
 @return? INVALID_DEFINITION : `missing callback`
*>
fn TreeStats? world_cast_ray_static(
  WorldId world,
  Pos origin,
  Vec3 translation,
  QueryFilter filter,
  CastResultFn fcn,
  void* context,
) {
    if (fcn == null) return INVALID_DEFINITION~;
    return world_cast_ray_static_raw(
        world: world,
        origin: origin,
        translation: translation,
        filter: filter,
        fcn: fcn,
        context: context,
    );
}

<*
 Queries static bodies only. May run alongside a step if the static scene stays unchanged.
 @param [&in] proxy
 @return? check_shape_proxy!
 @return? INVALID_DEFINITION : `missing callback or proxy`
*>
fn TreeStats? world_cast_shape_static(
  WorldId world,
  Pos origin,
  ShapeProxy* proxy,
  Vec3 translation,
  QueryFilter filter,
  CastResultFn fcn,
  void* context,
) {
    if (fcn == null) return INVALID_DEFINITION~;
    if (proxy == null) return INVALID_DEFINITION~;
    check_shape_proxy(*proxy)!;
    return world_cast_shape_static_raw(
        world: world,
        origin: origin,
        proxy: proxy,
        translation: translation,
        filter: filter,
        fcn: fcn,
        context: context,
    );
}
