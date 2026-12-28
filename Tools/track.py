"""Offline conversion from the original sign references to hand and arm landmarks.
Requires MediaPipe 0.10.21, numpy 1.26, Pillow. Run from the project root.
"""
from pathlib import Path
import sys
import numpy as np
from PIL import Image, ImageSequence
import mediapipe as mp

root = Path('.build/References')
output = Path('.build/Landmarks')
output.mkdir(exist_ok=True,parents=True)
Path('.build/Alphabet').mkdir(exist_ok=True)

def xyz(group, w, h):
    return np.array([(pt.x*w, pt.y*h, pt.z*w) for pt in group.landmark])

def track(path, pose, hands):
    target = (Path('.build/Alphabet') if path.suffix == '.jpg' else output) / (path.stem + '.npz')
    if target.exists():
        return
    is_letter = path.suffix == '.jpg'
    bodies, fingers, labels = [], [], []
    image = Image.open(path)
    w, h = image.size
    hands.reset()
    if not is_letter:
        pose.reset()
    for i, frame in enumerate(ImageSequence.Iterator(image)):
        rgb = np.asarray(frame.convert('RGB'))
        if not is_letter and (i%2 == 0 or i == image.n_frames - 1):
            body = pose.process(rgb).pose_landmarks
            bodies.append(xyz(body,w,h) if body else np.full((33,3),np.nan))
        else:
            bodies.append(np.full((33,3),np.nan))
        result = hands.process(rgb)
        pair, sides = np.full((2,21,3),np.nan), np.zeros(2)
        for j, hand in enumerate((result.multi_hand_landmarks or [])[:2]):
            pair[j] = xyz(hand,w,h)
            c = result.multi_handedness[j].classification[0]
            sides[j] = c.score if c.label == 'Right' else -c.score
        fingers.append(pair)
        labels.append(sides)
    np.savez_compressed(target, body=bodies, hands=fingers, side=labels, size=(w,h))
    print(path.stem,len(fingers),np.isfinite(np.array(fingers)[:,:,0,0]).sum(),flush=True)

if __name__ == '__main__':
    paths = sorted((root/'Letters').glob('*.jpg')) + sorted((root/'Signs').glob('*.webp'))
    with mp.solutions.pose.Pose(min_detection_confidence=.3, min_tracking_confidence=.35) as pose, \
         mp.solutions.hands.Hands(min_detection_confidence=.22,min_tracking_confidence=.32) as hands:
        for path in paths[int(sys.argv[1])::int(sys.argv[2])]:
            track(path,pose,hands)
