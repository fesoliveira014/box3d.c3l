module b3_test;

import b3;

fn void the_restitution_pass_count_is_read_back_and_clamped_into_range() @test {
    b3::WorldDef def = b3::default_world_def();
    b3::WorldId world = b3::create_world(&def)!!;
    defer b3::destroy_world(world);

    assert(world.restitution_iterations() == 2, "the default definition's count, exactly");

    world.set_restitution_iterations(7);
    int seven = world.restitution_iterations();
    world.set_restitution_iterations(b3::MAX_RESTITUTION_ITERATIONS + 40);
    int above = world.restitution_iterations();
    world.set_restitution_iterations(-5);
    int below = world.restitution_iterations();

    assert(seven == 7);
    assert(above == b3::MAX_RESTITUTION_ITERATIONS, "a count past the ceiling lands on it");
    assert(below == above, "a negative iteration count is ignored");
}

fn void restitution_propagation_is_off_by_default_and_toggles() @test {
    b3::WorldDef def = b3::default_world_def();
    b3::WorldId world = b3::create_world(&def)!!;
    defer b3::destroy_world(world);

    bool by_default = world.is_restitution_propagation_enabled();
    world.enable_restitution_propagation(true);
    bool enabled = world.is_restitution_propagation_enabled();
    world.enable_restitution_propagation(false);
    bool disabled = world.is_restitution_propagation_enabled();

    assert(!by_default);
    assert(enabled);
    assert(!disabled);
}

fn void the_isotropic_inertia_tolerance_is_read_back_and_clamped_into_zero_to_one() @test {
    b3::WorldDef def = b3::default_world_def();
    b3::WorldId world = b3::create_world(&def)!!;
    defer b3::destroy_world(world);

    float by_default = world.isotropic_inertia_tolerance();
    world.set_isotropic_inertia_tolerance(0.6);
    float set = world.isotropic_inertia_tolerance();
    world.set_isotropic_inertia_tolerance(3.0);
    float above = world.isotropic_inertia_tolerance();
    world.set_isotropic_inertia_tolerance(-2.0);
    float below = world.isotropic_inertia_tolerance();

    assert(by_default == (float)0.2, "the default definition's tolerance, exactly");
    assert(set == (float)0.6);
    assert(above == 1.0, "exact: the clamp writes its bound");
    assert(below == 0.0);
}

fn void both_solver_widths_hold_the_boxes_at_rest() @test {
    b3::WorldDef world_def = b3::default_world_def();
    b3::WorldId world = b3::create_world(&world_def)!!;
    defer b3::destroy_world(world);

    b3::BodyDef ground_def = b3::default_body_def();
    b3::BodyId ground = b3::create_body(world, &ground_def)!!;
    b3::ShapeDef shape_def = b3::default_shape_def();
    b3::BoxHull slab = b3::make_box_hull(50.0, 1.0, 50.0);
    b3::create_hull_shape(ground, &shape_def, &slab.base)!!;

    b3::BoxHull cube = b3::make_cube_hull(0.5);
    for (int i = 0; i < 4; i++) {
        b3::BodyDef body_def = b3::default_body_def();
        body_def.type = b3::BodyType.DYNAMIC;
        body_def.position = { (float)(i * 2), 1.5, 0.0 };
        b3::BodyId body = b3::create_body(world, &body_def)!!;
        b3::create_hull_shape(body, &shape_def, &cube.base)!!;
    }

    bool[2] modes = { true, false };
    foreach (fallback : modes) {
        world.enable_sse2_fallback(fallback);
        for (int i = 0; i < 3; i++) b3::world_step(world, 1.0f / 60.0f, 4);
        assert(world.counters().contact_count == 4);
        assert(world.counters().stack_used > 0);
    }
}

fn void pull_tasks_advance_the_body_once_and_leave_the_world_unlocked() @test {
    b3::WorldId world = a_world_with_gravity(-10);
    defer b3::destroy_world(world);
    b3::BodyId body = a_dynamic_sphere_at_height(world, 5);
    b3::TaskBatch batch = b3::world_begin_step(world, 0.1, 4);
    int ran;
    while (batch.count > 0) {
        foreach (task : batch.pending()) {
            assert(b3::task_type_name(task.type).str_view().len > 0);
            task.fcn(task.context);
            ran++;
        }
        foreach (task : batch.joins()) assert(task.deferred);
        batch = b3::world_continue_step(world);
    }
    assert(ran > 0 && batch.join_count == 0);
    assert(lies_between(body.linear_velocity().y, -1.001, -0.999));
    b3::world_step(world, 0.1, 4);
    assert(lies_between(body.linear_velocity().y, -2.001, -1.999));
    assert(b3::task_type_name(b3::TaskType.SOLVER).str_view() == "solve");
}

fn void* run_inline(b3::TaskFn task, void* task_context, void* user_context, b3::TaskType task_type) {
    int* count = (int*)user_context;
    if (b3::task_type_name(task_type).str_view().len > 0) (*count)++;
    task(task_context);
    return null;
}

fn void the_enqueue_hook_receives_task_types_without_a_finish_hook() @test {
    int calls;
    b3::WorldDef def = b3::default_world_def();
    def.worker_count = 2;
    def.enqueue_task = &run_inline;
    def.user_task_context = &calls;
    b3::WorldId world = b3::create_world(&def)!!;
    defer b3::destroy_world(world);
    for (int i = 0; i < 128; i++) a_dynamic_sphere_at_height(world, (float)i);
    b3::world_step(world, 1.0f / 60.0f, 4);
    assert(calls > 0 && calls == world.counters().enqueue_count);
}
