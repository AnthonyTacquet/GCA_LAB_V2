#include <cstdint> 
#include <iostream>
#include <vector>
#include <tuple>
#include <chrono>
#include <thread>

//#include <SDL2/SDL.h>
//#include <SDL2/SDL_image.h>
//#include <SDL2/SDL_timer.h>

using namespace std;

#define length 64
#define width 32

std::vector<tuple<int, int>> offsets;
std::vector<tuple<int, int>> offsets_top;
std::vector<tuple<int, int>> offsets_bottom;
std::vector<tuple<int, int>> offsets_left;
std::vector<tuple<int, int>> offsets_right;

std::vector<bool> useRules(std::vector<bool> current_doa, std::vector<uint8_t> neighbours) {
    std::vector<bool> next_doa(width *length);

    for (int xy = 0; xy < neighbours.size(); xy++) {
        // Pixel per pixel
        uint8_t pixel_neighbour = neighbours[xy];
        if (pixel_neighbour < 2 || pixel_neighbour > 3) {
            next_doa[xy] = false;
        } else if (pixel_neighbour == 3) {
            // Always stay alive if neighours == 3
            next_doa[xy] = true;
        } else {
            // If pixel_neighbour == 2
            next_doa[xy] = current_doa[xy];
        }
    }

    return next_doa;
}

std::vector<uint8_t> calculateNeighbours(std::vector<bool> current_doa) {
    std::vector<uint8_t> neighbours(width * length);

    std::vector<std::tuple<int,int>> offsets = {
        {-1,-1},{-1,0},{-1,1},
        {0,-1},        {0,1},
        {1,-1}, {1,0}, {1,1}
    };

    for (int xy = 0; xy < (width * length); xy++) {
        int x = xy % length;
        int y = xy / length;
 
        for (auto [ox, oy] : offsets) {
            int nx = (x + ox + length) % length;
            int ny = (y + oy + width) % width;
            neighbours[xy] += current_doa[nx + ny * length];
        }
        
    }

    return neighbours;
}

void setGlider(std::vector<bool>& current_doa){
    current_doa[4 + 4 * length] = true;
    current_doa[4 + 5 * length] = true;
    current_doa[4 + 3 * length] = true;
    current_doa[3 + 5 * length] = true;
    current_doa[2 + 4 * length] = true;
}

void generateRandom(std::vector<bool>& current_doa) {
    for (int xy = 0; xy < (length * width); xy++) {
        current_doa[xy] = rand() % 2;
    }
}

std::vector<bool> initialize() {
    std::vector<bool> current_doa(width * length);

    
    generateRandom(current_doa);

    return current_doa;
}

void print(std::vector<bool> current_doa) {
    // std::cout << "\033[H"; // Clear and move cursor
    std::cout << "\033[2J\033[H";

    for (int xy = 0; xy < (length * width); xy++) {
        std::cout << (current_doa[xy] ? "x" : " ") << " ";
        
        if (xy % length == 0)
            std::cout << "" << std::endl;
    }

    this_thread::sleep_for(chrono::milliseconds(150));
}


int main() {
/*     if (SDL_Init(SDL_INIT_EVERYTHING) != 0) {
        printf("error initializing SDL: %s\n", SDL_GetError());
    }
    SDL_Window* win = SDL_CreateWindow("GAME",
                                       SDL_WINDOWPOS_CENTERED,
                                       SDL_WINDOWPOS_CENTERED,
                                       1000, 1000, 0);
    while (1)
        ;

 */
    std::vector<bool> current_doa = initialize();

    while (true) {
        std::vector<uint8_t> neighbours = calculateNeighbours(current_doa);
        std::vector<bool> next_doa = useRules(current_doa, neighbours);
        print(current_doa);

        current_doa = next_doa;
    }

    return 0;
}




/* 


void print(std::vector<std::vector<bool>> current_doa) {
    for (int x = 0; x < current_doa.size(); x++) {
        for (int y = 0; y < current_doa[0].size(); y++) {
            std::cout << (current_doa[x][y] ? "x" : " ") << " ";
        }
        std::cout << "" << std::endl;
    }

    this_thread::sleep_for(chrono::milliseconds(100));
}

std::vector<std::vector<uint8_t>> calculateEdgeNeighbours(std::vector<std::vector<bool>> current_doa, std::vector<std::vector<uint8_t>> neighbours) {
    int w = current_doa.size();
    int h = current_doa[0].size();

    // TOP and BOTTOM (excluding corners)
    for (int x = 1; x < w - 1; x++) {
        // TOP (y = 0)
        int y = 0;
        for (auto [ox, oy] : offsets_top) {
            int nx = (x + ox + w) % w;
            int ny = (y + oy + h) % h;
            neighbours[x][y] += current_doa[nx][ny];
        }

        // BOTTOM (y = h-1)
        y = h - 1;
        for (auto [ox, oy] : offsets_bottom) {
            int nx = (x + ox + w) % w;
            int ny = (y + oy + h) % h;
            neighbours[x][y] += current_doa[nx][ny];
        }
    }

    // LEFT and RIGHT (excluding corners)
    for (int y = 1; y < h - 1; y++) {
        // LEFT (x = 0)
        int x = 0;
        for (auto [ox, oy] : offsets_left) {
            int nx = (x + ox + w) % w;
            int ny = (y + oy + h) % h;
            neighbours[x][y] += current_doa[nx][ny];
        }

        // RIGHT (x = w-1)
        x = w - 1;
        for (auto [ox, oy] : offsets_right) {
            int nx = (x + ox + w) % w;
            int ny = (y + oy + h) % h;
            neighbours[x][y] += current_doa[nx][ny];
        }
    }

    // CORNERS (handled cleanly with wrap)
    std::vector<std::tuple<int,int>> corner_offsets = {
        {-1,-1},{-1,0},{-1,1},
        {0,-1},        {0,1},
        {1,-1}, {1,0}, {1,1}
    };

    // (0,0)
    for (auto [ox, oy] : corner_offsets) {
        int nx = (0 + ox + w) % w;
        int ny = (0 + oy + h) % h;
        neighbours[0][0] += current_doa[nx][ny];
    }

    // (0, h-1)
    for (auto [ox, oy] : corner_offsets) {
        int nx = (0 + ox + w) % w;
        int ny = (h - 1 + oy + h) % h;
        neighbours[0][h-1] += current_doa[nx][ny];
    }

    // (w-1, 0)
    for (auto [ox, oy] : corner_offsets) {
        int nx = (w - 1 + ox + w) % w;
        int ny = (0 + oy + h) % h;
        neighbours[w-1][0] += current_doa[nx][ny];
    }

    // (w-1, h-1)
    for (auto [ox, oy] : corner_offsets) {
        int nx = (w - 1 + ox + w) % w;
        int ny = (h - 1 + oy + h) % h;
        neighbours[w-1][h-1] += current_doa[nx][ny];
    }

    return neighbours;
}

std::vector<std::vector<uint8_t>> calculateCenterNeighbours(std::vector<std::vector<bool>> current_doa, std::vector<std::vector<uint8_t>> neighbours) {
    // Exclude the edges zith 1 and -1
    for (int x = 1; x < neighbours.size() - 1; x++) {
        for (int y = 1; y < neighbours[0].size() -1; y++) {
            for (int i = 0; i < offsets.size(); i++) {
                int8_t ox = get<0>(offsets[i]);
                int8_t oy = get<1>(offsets[i]);

                neighbours[x][y] += current_doa[x + ox][y + oy];
            }
        }
    }

    return neighbours;
}


std::vector<std::vector<uint8_t>> calculateNeighbours(std::vector<std::vector<bool>> current_doa) {
    std::vector<std::vector<uint8_t>> neighbours(width, std::vector<uint8_t>(length));

    neighbours = calculateEdgeNeighbours(current_doa, neighbours);
    neighbours = calculateCenterNeighbours(current_doa, neighbours);

    return neighbours;
} 

    // Center offset
    offsets.push_back(make_tuple(0, 1));
    offsets.push_back(make_tuple(0, -1));
    offsets.push_back(make_tuple(1, 0));
    offsets.push_back(make_tuple(1, 1));
    offsets.push_back(make_tuple(-1, -1));
    offsets.push_back(make_tuple(-1, 1));
    offsets.push_back(make_tuple(1, -1));

    // Top offset
    offsets_top.push_back(make_tuple(1, 0));
    offsets_top.push_back(make_tuple(-1, 0));

    offsets_top.push_back(make_tuple(-1, 1));
    offsets_top.push_back(make_tuple(0, 1));
    offsets_top.push_back(make_tuple(1, 1));

    offsets_top.push_back(make_tuple(1, current_doa[0].size() - 1));
    offsets_top.push_back(make_tuple(0, current_doa[0].size() - 1));
    offsets_top.push_back(make_tuple(-1, current_doa[0].size() - 1));

    // Bottom offset
    offsets_bottom.push_back(make_tuple(1, 0));
    offsets_bottom.push_back(make_tuple(-1, 0));

    offsets_bottom.push_back(make_tuple(1, -1));
    offsets_bottom.push_back(make_tuple(0, -1));
    offsets_bottom.push_back(make_tuple(-1, -1));

    offsets_bottom.push_back(make_tuple(1, -(current_doa[0].size() - 1)));
    offsets_bottom.push_back(make_tuple(0, -(current_doa[0].size() - 1)));
    offsets_bottom.push_back(make_tuple(-1, -(current_doa[0].size() - 1)));

    // Left offset
    offsets_left.push_back(make_tuple(0, 1));
    offsets_left.push_back(make_tuple(0, -1));

    offsets_left.push_back(make_tuple(1, -1));
    offsets_left.push_back(make_tuple(1, 0));
    offsets_left.push_back(make_tuple(1, 1));

    offsets_left.push_back(make_tuple((current_doa.size() - 1), 1));
    offsets_left.push_back(make_tuple((current_doa.size() - 1), 0));
    offsets_left.push_back(make_tuple((current_doa.size() - 1), -1));

    // Right offset
    offsets_right.push_back(make_tuple(0, 1));
    offsets_right.push_back(make_tuple(0, -1));

    offsets_right.push_back(make_tuple(-1, -1));
    offsets_right.push_back(make_tuple(-1, 0));
    offsets_right.push_back(make_tuple(-1, 1));

    offsets_right.push_back(make_tuple(-(current_doa.size() - 1), 1));
    offsets_right.push_back(make_tuple(-(current_doa.size() - 1), 0));
    offsets_right.push_back(make_tuple(-(current_doa.size() - 1), -1)); 
    
    
*/