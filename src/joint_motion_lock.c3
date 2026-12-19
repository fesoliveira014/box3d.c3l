module b3;

<*
 @param [&in] def : `a definition from default_motion_lock_joint_def()`
 @return? check_joint_def!
 @return? INVALID_HANDLE : `the world is locked`
*>
fn MotionLockJointId? create_motion_lock_joint(WorldId world, MotionLockJointDef* def) {
    if (def == null) return INVALID_DEFINITION~;
    check_joint_def(world, &def.base)!;
    JointId joint = create_motion_lock_joint_raw(world, def).checked()!;
    return (MotionLockJointId)joint;
}

<*
 @return? check_joint_type!
*>
fn MotionLockJointId? JointId.as_motion_lock(self) {
    check_joint_type(self, JointType.MOTION_LOCK)!;
    return (MotionLockJointId)self;
}

<*
 @return? INDEX_OUT_OF_RANGE : `axis must be 0, 1 or 2 for x, y or z`
*>
fn void? MotionLockJointId.enable_linear_lock(self, int axis, bool flag) {
    if (axis < 0 || axis >= 3) return INDEX_OUT_OF_RANGE~;
    enable_linear_lock_raw(self, axis, flag);
}

<*
 @return? INDEX_OUT_OF_RANGE : `axis must be 0, 1 or 2 for x, y or z`
*>
fn bool? MotionLockJointId.is_linear_lock_enabled(self, int axis) {
    if (axis < 0 || axis >= 3) return INDEX_OUT_OF_RANGE~;
    return is_linear_lock_enabled_raw(self, axis);
}
