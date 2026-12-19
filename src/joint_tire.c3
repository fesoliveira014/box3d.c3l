module b3;

<*
 @param [&in] def : `a definition from default_tire_joint_def()`
 @return? check_joint_def!
 @return? INVALID_HANDLE : `the world is locked or a tire parameter is invalid`
*>
fn TireJointId? create_tire_joint(WorldId world, TireJointDef* def) {
    if (def == null) return INVALID_DEFINITION~;
    check_joint_def(world, &def.base)!;
    JointId joint = create_tire_joint_raw(world, def).checked()!;
    return (TireJointId)joint;
}

<*
 @return? check_joint_type!
*>
fn TireJointId? JointId.as_tire(self) {
    check_joint_type(self, JointType.TIRE)!;
    return (TireJointId)self;
}
