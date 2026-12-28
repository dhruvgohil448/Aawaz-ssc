"""Retarget offline MediaPipe data to Awaaz's 704-unit character.

Each frame has two arms in screen order, each with one elbow and the 21
MediaPipe hand joints. Store x, y and depth in quarter units, signed int16 LE.
"""
from pathlib import Path
import json
import numpy as np

media = Path('Awaaz/Media')

def interpolate(array):
    flat = array.reshape(len(array), -1)
    for column in flat.T:
        known = np.flatnonzero(np.isfinite(column))
        if len(known):
            column[:] = np.interp(np.arange(len(column)), known, column[known])
    return flat.reshape(array.shape)

def smooth(array):
    pad = np.pad(array, ((1,1),) + ((0,0),)*(array.ndim-1), mode='edge')
    return .2*pad[:-2] + .6*array + .2*pad[2:]

def neutral(side):
    pts = [[0,0],[24,-12],[41,-25],[53,-35],[61,-44]]
    for k, length in enumerate([132,141,132,112]):
        y = -15 + k*15
        for f in [0,.46,.76,1]:
            pts.append([58+(length-58)*f,y+19*f-5*f*f])
    hand = np.c_[pts,np.zeros(21)]
    hand[:,0] *= -side
    hand += [352+side*143,701,0]
    return np.vstack(([352+side*222,608,0],hand))

def sign(file):
    data = np.load(file)
    raw, h, sides = data['body'],data['hands'],data['side']
    if not np.isfinite(raw[:,0,0]).any():
        print('Missing body',file.stem)
        return
    body = interpolate(raw)
    shoulders = np.median(body[:,[12,11],:2],axis=0)
    cx, sy = shoulders.mean(axis=0)
    span = np.clip(shoulders[1,0]-shoulders[0,0],92,165)
    nose_y = np.median(body[:,0,1])
    sx = 265/span
    def project(pt):
        x,y,z = pt.T
        return np.c_[352+(x-cx)*sx, 452+(y-sy)*np.where(y<sy,158/np.clip(sy-nose_y,55,95),sx*.91),z*sx]
    n = len(body)
    offsets = np.full((n,2,21,3),np.nan)
    centers = np.full((n,2,3),np.nan)
    # Associate each detection with a wrist. Ignore duplicate and background detections.
    for i in range(n):
        candidates = []
        for j, hand in enumerate(h[i]):
            if not np.isfinite(hand[0,0]): continue
            length = np.linalg.norm(hand[9]-hand[0])
            if not .08*span < length < .51*span: continue
            for k, wrist in enumerate(body[i,[16,15]]):
                distance = np.linalg.norm(wrist[:2]-hand[0,:2])
                if distance > .38*span: continue
                penalty = 0 if (sides[i,j]>0) == bool(k) else 10
                candidates.append((distance+penalty,j,k))
        used = set()
        for cost,j,k in sorted(candidates):
            if j in used or np.isfinite(centers[i,k,0]): continue
            used.add(j)
            hand = h[i,j]
            centers[i,k] = hand[0]
            offsets[i,k] = hand - hand[0]
    arms = []
    for k,side in enumerate([-1,1]):
        rest = neutral(side)
        wrist = body[:,16-k].copy()
        valid = np.isfinite(centers[:,k,0])
        if not valid.any():
            if min(wrist[:,1]) < sy+.83*span:
                print('Check hand',file.stem,k,round(min(wrist[:,1])))
            arms.append(np.tile(rest,(n,1,1)))
            continue
        # Use hand tracking while visible, and the body track on entry and exit.
        wrist[valid,:2] = centers[valid,k,:2]
        center = project(wrist)
        local = interpolate(offsets[:,k])
        palm = np.median(np.linalg.norm(local[valid,9],axis=1))
        scale = np.clip(77/palm, .93*sx, 1.48*sx)
        joints = local*scale + center[:,None,:]
        elbow = project(body[:,14-k])
        elbow[:,0] = np.clip(elbow[:,0],62,642)
        elbow[:,1] = np.clip(elbow[:,1],354,682)
        arm = np.concatenate((elbow[:,None], joints),axis=1)
        weight = np.clip((sy+1.4*span-wrist[:,1])/(.50*span),0,1)
        weight = np.minimum(weight,np.clip((305-wrist[:,1])/44,0,1))
        # Soften rapid lifts at the edge of the reference, without blurring
        # finger movement while signing. Keep the entire hand in view even
        # when the reference signer reaches beyond the character's wingspan.
        for _ in range(3):
            weight = smooth(weight)
        for axis, upper in enumerate((681,742)):
            lower = joints[:,:,axis].min(axis=1)
            higher = joints[:,:,axis].max(axis=1)
            shift = np.maximum(0, 23-lower) - np.maximum(0,higher-upper)
            arm[:,1:,axis] += shift[:,None]
            arm[:,0,axis] += shift*.32
        arm[:,0,0] = np.clip(arm[:,0,0],57,647)
        arm[:,0,1] = np.clip(arm[:,0,1],205,697)
        arms.append(smooth(rest+(arm-rest)*weight[:,None,None]))
    frames = np.stack(arms,axis=1)
    if np.max(np.ptp(frames[:,:,:,0:2],axis=0))<30:
        print('Little motion',file.stem)
    # Cut long still lead-ins and tails. Give fast reaches more time so each
    # finger remains legible without slowing the pauses within the actual sign.
    rest = np.stack([neutral(-1), neutral(1)])
    active = np.flatnonzero(np.abs(frames[...,:2]-rest[...,:2]).max(axis=(1,2,3)) > 5)
    if len(active):
        frames = frames[max(0,active[0]-3):active[-1]+5]
    timed = [frames[0]]
    for previous, current in zip(frames,frames[1:]):
        travel = np.linalg.norm((current-previous)[:,:,:2],axis=2).max()
        steps = int(np.ceil(travel/88))
        for i in range(1,steps):
            timed.append(previous+(current-previous)*i/steps)
        timed.append(current)
    save(np.stack(timed),media/'Signs'/(file.stem+'.pose'))
    return len(timed)

def save(frames,path):
    assert frames.shape[1:] == (2,22,3) and np.isfinite(frames).all(), path
    (frames*4).round().astype('<i2').tofile(path)

# Complete fingers occluded by the opposite hand in the alphabet reference.
# Guides are in 120-unit reference coordinates, ordered wrist, thumb, index to pinky.
def guided(wrist,base,tips):
    points = [wrist]
    for joint,(knuckle,tip) in enumerate(zip(base,tips)):
        start,end = np.array(knuckle),np.array(tip)
        if joint == 0:
            points.append((np.array(wrist)+start)*.5)
            points.extend([start, (start+end)*.5,end])
        else:
            points.extend([start,start*.55+end*.45,start*.24+end*.76,end])
    return np.c_[points,np.zeros(21)]

def letter(file):
    d = np.load(file)
    key = file.stem
    refs = [p*120/max(d['size']) for p in d['hands'][0] if np.isfinite(p[0,0])]
    refs.sort(key=lambda p:p[0,0])
    if key == 'H':
        refs.append(guided([105,55],[[84,64],[80,29],[85,24],[91,22],[98,20]],
                            [[59,68],[48,8],[56,3],[67,3],[77,4]]))
    if key == 'J':
        refs.insert(0,guided([15,77],[[30,39],[49,36],[54,42],[56,50],[57,59]],
                             [[31,8],[84,8],[60,56],[60,64],[57,70]]))
    if key == 'K':
        refs.insert(0,guided([19,116],[[44,86],[18,73],[28,76],[37,83],[46,89]],
                             [[56,96],[16,20],[51,91],[48,100],[47,108]]))
        refs[1][8,:2]=[22,44]
    if key == 'R':
        refs.insert(0,guided([14,104],[[44,77],[43,67],[45,76],[39,81],[34,87]],
                             [[56,84],[57,52],[59,84],[54,91],[48,96]]))
    if key == 'T':
        refs.append(guided([105,16],[[87,25],[74,11],[78,19],[85,23],[91,25]],
                           [[84,41],[33,16],[73,34],[80,33],[87,30]]))
    if key == 'W':
        left=guided([22,98],[[47,48],[41,47],[36,41],[32,35],[30,29]],
                    [[71,34],[84,21],[81,15],[78,10],[74,7]])
        right=left.copy()
        right[:,0]=103-left[:,0]
        refs=[left,right]
    if key in 'ABEF':
        joint = 4 if key=='A' else 8
        refs[0][joint,:2]=refs[1][joint,:2]=(refs[0][joint,:2]+refs[1][joint,:2])/2
    allpts = np.vstack(refs)
    center = (allpts.max(axis=0)+allpts.min(axis=0))/2
    scale = min(2.45,245/max(np.ptp(allpts[:,:2],axis=0)))
    arms = [neutral(-1), neutral(1)]
    for i,ref in enumerate(refs):
        k = 1 if len(refs)==1 else i
        hand = (ref-center)*scale+[352,546,0]
        hand[:,2] -= hand[0,2]
        elbow = [133 if k==0 else 571,638,0]
        arms[k] = np.vstack((elbow,hand))
    save(np.array([arms]),media/'Letters'/(key+'.pose'))

if __name__ == '__main__':
    for path in sorted(Path('.build/Alphabet').glob('*.npz')): letter(path)
    manifest = media/'Signs'/'dictionary.json'
    words = json.loads(manifest.read_text())
    for item in words.values():
        path = Path('.build/Landmarks')/(item['name']+'.npz')
        if path.exists():
            count = sign(path)
            if count: item['count'] = count
    manifest.write_text(json.dumps(words, indent=1, sort_keys=True) + '\n')
