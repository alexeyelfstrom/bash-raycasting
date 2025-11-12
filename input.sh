#!/bin/bash

# map
# (#) - wall
# (_) - empty space
# (0) - camera
map_text="
###########
#_________#
#___###___#
#___###___#
#_________#
#______0__#
###########
"

# camera
CAM_ANGLE_DEG=-90    # camera angle in degrees
FOV_DEG=120          # field of view
MAX_DEPTH=20         # maximum beam range