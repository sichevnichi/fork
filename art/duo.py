"""Bake full-body attacks, locomotion and reactions into both companion rigs."""
for hero in ("Ronin","Ranger"):
    """Blender 5, run in background. Author actions on the game skeleton at 60 fps."""
    from pathlib import Path
    import math,bpy
    from math import sin,cos,tau,pi
    from mathutils import Quaternion,Euler,Vector
    src=Path(__file__).resolve().parent
    bpy.ops.wm.open_mainfile(filepath=str(src/(hero+'.blend')))
    scene=bpy.context.scene
    scene.render.fps=60
    rig=next(o for o in scene.objects if o.type=='ARMATURE')
    mesh=next(o for o in scene.objects if o.type=='MESH' and o.parent==rig)
    rig.animation_data_clear()
    for a in list(bpy.data.actions): bpy.data.actions.remove(a)
    rig.animation_data_create()
    bpy.context.view_layer.objects.active=rig
    bpy.ops.object.select_all(action='SELECT')
    rig.select_set(True);mesh.select_set(True)

    fox=hero=='Ranger'
    def ramp(x,a,b):
        v=max(0.,min(1.,(x-a)/(b-a)))
        return v*v*(3.-2*v)
    def pulse(t,a,b,c,d):
        return ramp(t,a,b)*(1.-ramp(t,c,d))
    clips={'Idle':138,'Step':29,'Reverse':29,'Left':29,'Right':29,'Dart':23 if fox else 15,'Lash':23 if fox else 15,'Focus':39,'Blink':16,'Well':29,'Tempest':63,'Hurt':17,'Dazed':36,'Death':58}
    if not fox: clips.update({'Slash_R':20,'Slash_L':20,'Flurry':36})
    def pose(name,f,frames):
        u=f/frames
        t=tau*u
        turn=-.12 if fox else -.38
        lean=.145+.035*sin(t)
        bank=.04
        chin=-.31
        arm=-.13 if fox else -.38
        fore=-.09 if fox else -.24
        other=-.12 if fox else .18
        curl=0 if fox else -.34
        cast=.0
        reach=.0
        yaw=-.48
        shaft=-.09
        bend=.235
        sail=.19
        tail=.27*sin(t-.7)
        hips=.12
        depth=-.067+.014*sin(t)
        shift=.0
        slide=0.
        roll=spin=0.
        stride=.21
        side=.12
        knee=.0
        lag=.12*cos(t-.26)
        if name in ('Step','Reverse','Left','Right'):
            direction={'Step':1,'Reverse':-1}.get(name,0)
            lateral={'Left':-1,'Right':1}.get(name,0)
            stride=direction*.82*sin(t)
            side+=lateral*.57*sin(t)
            knee=cos(t)*(-1 if name in ('Left','Reverse') else 1)
            bend=.157
            turn+=.21*sin(t)
            hips-=.19*sin(t)
            depth+=.063*abs(sin(t))
            shift+=.065*cos(t)
            bank-=.2*lateral
            lean+=.18*direction
            if not fox:
                arm+=.43*stride
                other-=.72*stride
                yaw+=.36*cos(t)
            sail=.55
            tail=.46*sin(t-.9)
        elif name in ('Slash_R','Slash_L'):
            # Heavy opening cuts: a full coil and a wide 180-degree horizontal sweep.
            sign=1 if name=='Slash_R' else -1
            wind=pulse(f,0.,4.5,6.5,10.5)
            drive=pulse(f,6.,10.,12.5,20.5)
            follow=pulse(f,9.5,14.5,17.,20.5)
            stride+=.38*drive+.10*wind
            depth-=.16*drive+.075*wind
            shift+=sign*(.15*wind-.16*drive)
            slide+=.22*drive-.10*wind
            sail+=.80*follow+.18*wind
            turn+=sign*(-1.25*wind+2.15*drive+.36*follow)
            hips+=sign*(.50*drive-.40*wind)
            lean+=.42*drive-.22*wind+.14*follow
            bank+=sign*(.30*wind-.38*follow)
            arm-=1.25*wind+.86*drive
            fore-=.78*wind-.18*drive
            other+=1.12*drive-.72*wind
            cast=.80*wind-.36*drive
            reach=.70*drive
            yaw+=sign*(.88*wind-2.0*follow)
            shaft-=.86*wind+.30*drive
        elif name=='Flurry':
            # Five quick straight thrusts (frames 3/9/15/21/27 at 60 fps): coil, then stab.
            for i in range(5):
                s=3+i*6
                heavy=1.12 if i==4 else 1.
                if i==0:
                    coil=pulse(f,0.,1.0,1.6,2.6)
                    thrust=pulse(f,1.8,2.8,3.6,6.2)
                else:
                    coil=pulse(f,s-3.2,s-1.8,s-1.0,s+.2)
                    thrust=pulse(f,s-1.0,s,s+.8,s+3.4)
                # Recoil: sword arm folds back, knees give a little.
                arm+=.18*coil*heavy
                cast+=.50*coil
                shaft+=1.19*coil
                fore-=1.16*coil
                lean-=.25*coil
                turn+=.38*coil
                other+=.42*coil
                yaw+=.08*coil
                hips-=.08*coil
                depth-=.013*coil
                stride-=.03*coil
                side+=.02*coil
                bend+=.045*coil
                slide-=.04*coil
                # Stab: arm locked forward with the blade at chest height, torso drives in.
                arm-=1.22*thrust*heavy
                cast+=.40*thrust
                shaft+=.69*thrust
                fore+=.24*thrust
                lean+=.405*thrust*heavy
                turn+=.58*thrust*heavy
                other+=.37*thrust
                yaw+=.08*thrust
                hips-=.04*thrust
                stride+=.11*thrust
                slide+=.18*thrust*heavy
                sail+=.20*thrust
        elif name in ('Dart','Lash','Focus','Well','Tempest'):
            sign=-1 if name=='Lash' else 1
            wind=pulse(u,0,.12,.19,.38)
            drive=pulse(u,.14,.365,.46,.91)
            follow=pulse(u,.28,.52,.62,1.)
            stride+=.32*drive
            depth-=.115*drive+.05*wind
            shift+=sign*(.09*wind-.11*drive)
            slide+=.12*drive-.058*wind
            sail+=.43*follow
            if fox:
                if name=='Well':
                    lean+=.86*drive
                    bend+=.88*drive
                    depth-=.32*drive
                    arm-=.59*drive
                    turn+=.48*follow
                    shaft+=.57*drive
                else:
                    kick=pulse(u,.05,.22,.27,.54)
                    if name=='Tempest':
                        kick=sin(t*3)*.52*drive
                        shaft-=.92*drive
                        lean-=.39*drive
                    lean-=.25*kick
                    turn+=sign*.15*follow
                    arm+=.33*kick-.57*follow
                    other+=.17*kick
                    curl-=.13*follow
                    shaft-=.41*kick if name=='Focus' else .2*kick
                    tail-=.49*follow
            elif name=='Focus':
                guard=pulse(u,0,.12,.68,1.)
                turn+=.71*guard
                lean-=.23*guard
                yaw+=1.46*guard
                arm-=.76*guard
                fore-=.45*guard
                other-=1.17*guard
                shaft-=1.4*guard
                depth-=.117*guard
            elif name=='Well':
                lean+=.71*drive
                turn+=1.21*drive
                arm-=1.04*drive
                other+=.94*drive
                yaw-=1.46*follow
                stride+=.49*drive
                cast=.37*drive
            elif name=='Tempest':
                spin=t*2
                turn+=.38*sin(t*3)
                arm-=1.03*drive
                other-=.66*drive
                cast=.78*drive
                reach=.95*drive
                yaw-=1.66*drive
                lean-=.16*drive
                shaft-=.47*sin(t*3)
                sail+=.48*drive
            else:
                turn+=sign*(-.82*wind+1.49*drive)
                hips+=sign*(.34*drive-.27*wind)
                lean+=.31*drive-.17*wind
                bank+=sign*(.24*wind-.31*follow)
                arm-=.93*wind+.67*drive
                fore-=.58*wind-.12*drive
                other+=.83*drive-.51*wind
                cast=.61*wind-.26*drive
                reach=.55*drive
                yaw+=sign*(.61*wind-1.6*follow)
                shaft-=.68*wind+.24*drive
        elif name=='Blink':
            tuck=sin(pi*u)
            if fox:
                roll=tau*ramp(u,.04,.96)
                depth-=.34*tuck
                bend+=1.32*tuck
                chin+=.69*tuck
                lean+=.74*tuck
                stride-=.17*tuck
                tail+=.7*tuck
            else:
                lean+=.81*tuck
                turn+=.66*tuck
                depth-=.24*tuck
                stride+=.67*tuck
                arm+=.82*tuck
                other-=1.04*tuck
                yaw-=1.51*tuck
            sail+=.94*tuck
        elif name=='Death':
            fall=ramp(u,.05,.73)
            depth-=.869*fall
            roll=-1.52*fall
            bend+=.36*sin(pi*u)
            arm+=.65*fall
            other-=.43*fall
            chin+=.51*fall
        elif name in ('Hurt','Dazed'):
            stun=.73+.16*sin(t) if name=='Dazed' else pulse(u,0,.18,.27,1.)
            lean+=.48*stun if name=='Dazed' else -.41*stun
            chin+=.36*stun
            turn+=.34*stun
            depth-=.12*stun
            arm+=.53*stun
            other-=.59*stun
        q={'Pelvis':(roll,hips+spin,0.),'Spine':(lean,turn,bank),'Head':(chin-.55*lean,-.79*turn,-.59*bank),
           'Arm_R':(arm,0.,cast),'Arm_L':(other,0.,-reach),'Elbow_R':(fore,.0,.0),'Elbow_L':(curl,0.,0.),
           'Grip_R':(0.,yaw if not fox else 0.,.0),'Grip_L':(0.,0.,0.),'Mantle':(sail+lag,tail*.48,.18*turn)}
        if fox:q['Tail']=(.16+.14*cos(t),tail,.09+lag)
        for suffix,k in [('_L',-1),('_R',1)]:
            flex=bend+max(0.,-k*knee)*1.12
            q['Thigh'+suffix]=(k*stride-flex*.59,0.,k*side)
            q['Calf'+suffix]=(flex,0.,0.)
        q={key:Euler(v,'ZXY').to_quaternion() for key,v in q.items() if key in rig.pose.bones}
        if fox:
            arm_frame=q['Spine']@q['Arm_L']@q['Elbow_L']
            q['Grip_L']=arm_frame.inverted()@Euler((shaft,-hips,.04*lag),'ZXY').to_quaternion()
        else:
            q['Grip_R']=Euler((shaft,yaw,.12*lag),'ZXY').to_quaternion()
        return q,(shift,depth,slide)
    for name,length in clips.items():
        action=bpy.data.actions.new(name);action.use_fake_user=True
        rig.animation_data.action=action
        prev={}
        for f in range(length+1):
            scene.frame_set(f)
            poses,offset=pose(name,f,length)
            for key,q in poses.items():
                b=rig.pose.bones[key]
                if key in prev and prev[key].dot(q)<0:q.negate()
                prev[key]=q;b.rotation_mode='QUATERNION';b.rotation_quaternion=q
                b.keyframe_insert(data_path='rotation_quaternion',frame=f,group=key)
                if key=='Pelvis':
                    b.location=offset;b.keyframe_insert(data_path='location',frame=f,group=key)
        rig.animation_data.action=None
    rig.animation_data.action=bpy.data.actions['Idle']
    scene.frame_start=0;scene.frame_end=156;scene.frame_set(0)
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(src/(hero+'.blend')))
    bpy.ops.export_scene.gltf(filepath=str(src.parent/'game'/'models'/(hero+'.glb')),export_format='GLB',use_selection=True,export_animations=True,export_animation_mode='ACTIONS',export_frame_range=False,export_force_sampling=True)
    print(hero,len(clips),'clips',len(rig.pose.bones),'bones')
