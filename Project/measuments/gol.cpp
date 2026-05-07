#include <cstdint> 
#include <iostream>
#include <vector>
#include <tuple>
#include <chrono>
#include <thread>
#include <printf.h>

using namespace std;

#define length 1000
#define width 1000

#define ITERATIONS 1000

#define MASK_R 0xff000000
#define MASK_G 0x00ff0000
#define MASK_B 0x0000ff00
#define MASK_N 0x000000ff


std::vector<std::vector<u_int32_t>> useRules(std::vector<std::vector<u_int32_t>> current_doa, std::vector<std::vector<u_int32_t>> neighbours) {
    std::vector<std::vector<u_int32_t>> next_doa(width, std::vector<u_int32_t>(length));
    
    for (int x = 0; x < neighbours.size(); x++) {
        for (int y = 0; y < neighbours[0].size(); y++) {
            // Pixel per pixel
            uint8_t pixel_neighbour = neighbours[x][y] & MASK_N;
            if (pixel_neighbour < 2 || pixel_neighbour > 3) {
                next_doa[x][y] = 0;
            } else if (pixel_neighbour == 3) {
                // Always stay alive if neighours == 3
                next_doa[x][y] = neighbours[x][y];
            } else {
                // If pixel_neighbour == 2
                next_doa[x][y] = current_doa[x][y];
            }
        }
    }
    
    return next_doa;
}

std::vector<std::vector<u_int32_t>> calculateNeighbours(std::vector<std::vector<u_int32_t>> current_doa) {
    int w = current_doa.size();
    int h = current_doa[0].size();
    
    std::vector<std::vector<u_int32_t>> neighbours(w, std::vector<u_int32_t>(h, 0));
    
    std::vector<std::tuple<int,int>> offsets = {
        {-1,-1},{-1,0},{-1,1},
        {0,-1},        {0,1},
        {1,-1}, {1,0}, {1,1}
    };
    
    for (int x = 0; x < w; x++) {
        for (int y = 0; y < h; y++) {
            u_int32_t avg_R = 0;
            u_int32_t avg_G = 0;
            u_int32_t avg_B = 0;

            neighbours[x][y] = 0;
            
            for (auto [ox, oy] : offsets) {
                
                int nx = (x + ox + w) % w;
                int ny = (y + oy + h) % h;
                
                if (current_doa[nx][ny] > 0){
                    
                    neighbours[x][y]++;
                    avg_R += (current_doa[nx][ny] & MASK_R) >> 24;
                    avg_G += (current_doa[nx][ny] & MASK_G) >> 16;
                    avg_B += (current_doa[nx][ny] & MASK_B) >> 8;
                }
            }
            
            u_int32_t count = neighbours[x][y]; // save before overwrite
            
            if (count > 0) {                
                int var_R = (rand() % 41 - 20);
                int var_G = (rand() % 41 - 20);
                int var_B = (rand() % 41 - 20);
                
                int val_R = (avg_R / count) + var_R;
                int val_G = (avg_G / count) + var_G;
                int val_B = (avg_B / count) + var_B;

                
                //printf("R: %u, G: %u, B: %u\n", val_R, val_G, val_B);
                
                neighbours[x][y] = ((val_R < 255 && val_R > 50 ? val_R : val_R < 50 ? 60 : 235) << 24)
                | ((val_G < 255 && val_G > 50 ? val_G : val_G < 50 ? 60 : 235) << 16)
                | ((val_B < 255 && val_B > 50 ? val_B : val_B < 50 ? 60 : 235) << 8)
                | count; // preserve count in low byte for useRules
            } else {
                neighbours[x][y] = 0;
            }
        }
    }
    
    return neighbours;
}

void generateRandom(std::vector<std::vector<u_int32_t>>& current_doa) {
    for (int x = 0; x < current_doa.size(); x++) {
        for (int y = 0; y < current_doa[0].size(); y++) {
            u_int32_t r=rand()%256, g=rand()%256, b=rand()%256;
            
            if(!r&&!g&&!b) 
            r=255; 
            
            current_doa[x][y] = (rand()%2)==1 ? ((r<<24)|(g<<16)|(b<<8)) : 0;
        }
    }
}

std::vector<std::vector<u_int32_t>> initialize() {
    std::vector<std::vector<u_int32_t>> current_doa(width, std::vector<u_int32_t>(length));
    
    return current_doa;
}


std::vector<std::vector<u_int32_t>> random_pattern() {
    std::vector<std::vector<u_int32_t>> current_doa(width, std::vector<u_int32_t>(length));
    
    generateRandom(current_doa);
    
    return current_doa;
}

void print_progress(int current, int end, double time_ms) {
    int percent = (current * 100) / end;

    // Return cursor to start of line
    std::cout << "\r";

    std::cout << "Progress [";

    const int barWidth = 50;

    int filled = (percent * barWidth) / 100;

    for (int i = 0; i < barWidth; i++) {
        if (i < filled)
            std::cout << "#";
        else
            std::cout << " ";
    }

    std::cout << "] ";

    std::cout << percent << "%";
    std::cout << " | time: " << (time_ms / 1000.0f) << "s";
    std::cout << " | iter: " << current << "/" << end;
    std::cout << " | matrix: " << length << "x"s << width;
    // Force terminal update
    std::cout << std::flush;
}


int main() {
    std::vector<std::vector<u_int32_t>> current_doa = random_pattern();

    auto start = std::chrono::high_resolution_clock::now();

    print_progress(0, ITERATIONS, 0);

    for (int i = 0; i < ITERATIONS; i++) {
        std::vector<std::vector<u_int32_t>> neighbours =
            calculateNeighbours(current_doa);

        std::vector<std::vector<u_int32_t>> next_doa =
            useRules(current_doa, neighbours);

        current_doa = next_doa;

        // Measure intermediate
        if (i % 50 == 0) {
            auto middle = std::chrono::high_resolution_clock::now();
            std::chrono::duration<double, std::milli> time = middle - start;

            print_progress(i, ITERATIONS, time.count());
        }
    }

    auto end = std::chrono::high_resolution_clock::now();

    std::chrono::duration<double, std::milli> total_time = end - start;

    print_progress(ITERATIONS, ITERATIONS, total_time.count());

    std::cout << "\nFINISHED" << std::endl;
    std::cout << "TOTAL TIME: " << (total_time.count() / 1000.0f) << "s" << std::endl;

    return 0;
}