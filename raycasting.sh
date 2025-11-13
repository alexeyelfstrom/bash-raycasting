#!/bin/bash

# connect input
source ./input.sh

# map to array
IFS=$'\n' read -rd '' -a MAP <<< "$(echo "$map_text" | sed '/^$/d')"
HEIGHT=${#MAP[@]}
WIDTH=${#MAP[0]}

# looking for a camera
for ((y=0; y<HEIGHT; y++)); do
  line="${MAP[$y]}"
  for ((x=0; x<WIDTH; x++)); do
    if [[ "${line:$x:1}" == "0" ]]; then
      CAM_X=$(echo "$x + 0.5" | bc -l)
      CAM_Y=$(echo "$y + 0.5" | bc -l)
    fi
  done
done

if [ -z "$CAM_X" ] || [ -z "$CAM_Y" ]; then
    echo "incorrect camera position"
    exit 1
fi

# math functions
math_radians() { echo "$1 * a(1) * 4 / 180" | bc -l; }
math_cos() { echo "c($1)" | bc -l; }
math_sin() { echo "s($1)" | bc -l; }
math_abs() { local val=$1; echo "$(bc -l <<< "if ($val < 0) -1 * $val else $val")"; }
to_int() { local num="$1"; echo "${num%%.*}"; }

CAM_ANGLE=$(math_radians $CAM_ANGLE_DEG)
FOV=$(math_radians $FOV_DEG)

SCREEN_WIDTH=$(tput cols)
SCREEN_HEIGHT=$(($(tput lines) - 1)) 

angle_delta() {
    cos_val=$(echo "$1 + 0.000001" | bc -l)
    result=$(echo "1 / $cos_val" | bc -l)
    echo $(math_abs $result)
}

calc_depth() {
    cos_val=$(echo "$4 + 0.000001" | bc -l)
    depth=$(echo "($1 - $2 + (1 - $3) / 2) / $cos_val" | bc -l)
    echo $(math_abs $depth)
}

# cast a single ray from (x, y) at a given angle and return distance to the nearest wall
cast_ray() {
    local x="$1" y="$2" angle="$3"
    
    local map_x=$(to_int "$x")
    local map_y=$(to_int "$y")

    local cos_a=$(math_cos "$angle")
    local sin_a=$(math_sin "$angle")

    local delta_x=$(angle_delta "$cos_a")
    local delta_y=$(angle_delta "$sin_a")

    local step_x side_dist_x
    if (( $(echo "$cos_a < 0" | bc -l) )); then
        step_x=-1
        side_dist_x=$(echo "($x - $map_x) * $delta_x" | bc -l)
    else
        step_x=1
        side_dist_x=$(echo "($map_x + 1.0 - $x) * $delta_x" | bc -l)
    fi

    local step_y side_dist_y
    if (( $(echo "$sin_a < 0" | bc -l) )); then
        step_y=-1
        side_dist_y=$(echo "($y - $map_y) * $delta_y" | bc -l)
    else
        step_y=1
        side_dist_y=$(echo "($map_y + 1.0 - $y) * $delta_y" | bc -l)
    fi

    local depth=0

    # perform DDA algorithm to step through the map until a wall or max depth is reached
    while (( $(echo "$depth < $MAX_DEPTH" | bc -l) )); do
        if (( $(echo "$side_dist_x < $side_dist_y" | bc -l) )); then
            side_dist_x=$(echo "$side_dist_x + $delta_x" | bc -l)
            map_x=$(echo "$map_x + $step_x" | bc -l)
            depth=$(calc_depth "$map_x" "$x" "$step_x" "$cos_a")
        else
            side_dist_y=$(echo "$side_dist_y + $delta_y" | bc -l)
            map_y=$(echo "$map_y + $step_y" | bc -l)
            depth=$(calc_depth "$map_y" "$y" "$step_y" "$sin_a")
        fi

        # stop if ray goes outside the map
        if (( $(echo "$map_x < 0" | bc -l) )) || (( $(echo "$map_x >= $WIDTH" | bc -l) )) || \
           (( $(echo "$map_y < 0" | bc -l) )) || (( $(echo "$map_y >= $HEIGHT" | bc -l) )); then
            echo "$MAX_DEPTH"
            return
        fi

        # return distance if a wall is hit
        local cell="${MAP[$(to_int "$map_y")]:$(to_int "$map_x"):1}"
        if [[ "$cell" == "#" ]]; then
            echo "$depth"
            return
        fi
    done

    # if no wall found return max depth
    echo "$MAX_DEPTH"
}

render() {
    echo "starting raycasting (this will take a while)" 

    local -a result
    for ((row=0; row<SCREEN_HEIGHT; row++)); do
        result[$row]=""
    done

    for ((col=0; col<SCREEN_WIDTH; col++)); do
        ray_angle=$(bc -l <<< "$CAM_ANGLE - $FOV/2 + $FOV * $col / $SCREEN_WIDTH")
        depth=$(cast_ray "$CAM_X" "$CAM_Y" "$ray_angle")
        depth=$(bc -l <<< "$depth * c($ray_angle - $CAM_ANGLE)")

        wall_height=$(bc -l <<< "$SCREEN_HEIGHT / ($depth + 0.0001)")
        wall_height=${wall_height%.*}

        for ((row=0; row<SCREEN_HEIGHT; row++)); do
            if (( row < (SCREEN_HEIGHT - wall_height)/2 )); then
                result[$row]+=" "
            elif (( row >= (SCREEN_HEIGHT - wall_height)/2 && row < (SCREEN_HEIGHT + wall_height)/2 )); then
                # wall shading based on distance
                if (( $(echo "$depth < 1" | bc -l) )); then
                    char="█"
                elif (( $(echo "$depth < 2" | bc -l) )); then
                    char="▓"
                elif (( $(echo "$depth < 3" | bc -l) )); then
                    char="▒"
                elif (( $(echo "$depth < 4" | bc -l) )); then
                    char="░"
                elif (( $(echo "$depth < 5" | bc -l) )); then
                    char="\033[38;5;238m░\033[0m"
                else
                    char="\033[38;5;232m░\033[0m"
                fi
                result[$row]+="$char"
            else
                # floor shading based on distance 
                floor_distance=$(bc -l <<< "($row - $SCREEN_HEIGHT/2) / ($SCREEN_HEIGHT/2)")
                if (( $(echo "$floor_distance > 0" | bc -l) )); then
                    if (( $(echo "$floor_distance < 0.25" | bc -l) )); then
                        char="\033[38;5;232m.\033[0m"
                    elif (( $(echo "$floor_distance < 0.5" | bc -l) )); then
                        char="\033[38;5;238m~\033[0m"
                    elif (( $(echo "$floor_distance < 0.75" | bc -l) )); then
                        char="\033[38;5;250m-\033[0m"
                    else
                        char="_"
                    fi
                    result[$row]+="$char"
                else
                    result[$row]+=" "
                fi
            fi
        done
    done

    for ((row=0; row<SCREEN_HEIGHT; row++)); do
        echo -e "${result[$row]}"
    done
}

render