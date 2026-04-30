#include <cstdint> 
#include <iostream>
#include <vector>
#include <tuple>
#include <chrono>
#include <thread>
#include <printf.h>

// g++ gol.cpp -o gol -lSDL2

#include <SDL2/SDL.h>
#include <SDL2/SDL_timer.h>

using namespace std;

#define length 1080
#define width 1920

#define window_x 1920
#define window_y 1080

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

void setGlider(std::vector<std::vector<u_int32_t>>& current_doa){
    current_doa[4][4] = true;
    current_doa[4][5] = true;
    current_doa[4][3] = true;
    current_doa[3][5] = true;
    current_doa[2][4] = true;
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

int main() {
    if (SDL_Init(SDL_INIT_VIDEO) != 0) {
        printf("error initializing SDL: %s\n", SDL_GetError());
        return 1;
    }
    
    SDL_Window* win = SDL_CreateWindow("GAME",
        SDL_WINDOWPOS_CENTERED,
        SDL_WINDOWPOS_CENTERED,
        window_x, window_y,
        SDL_WINDOW_SHOWN);
    
    SDL_Renderer* renderer = SDL_CreateRenderer(win, -1, SDL_RENDERER_ACCELERATED);
    
    bool running = true;
    bool pause = true;
    
    SDL_Event event;
    
    
    std::vector<std::vector<u_int32_t>> current_doa = initialize();
    
    while (running) {
        while (SDL_PollEvent(&event)) {
            if (event.type == SDL_QUIT) {
                running = false;
            } else if (event.type == SDL_MOUSEBUTTONDOWN) {
                float mouseX = event.button.x;
                float mouseY = event.button.y;
                
                int x = (int) ((width / (float) window_x) * mouseX);
                int y = (int) ((length / (float) window_y) * mouseY);
                
                //std::cout << x << ":" << y << std::endl;
                //std::cout << mouseX << ":" << mouseY << std::endl;
                
                //setGlider(current_doa);
                
                if (event.button.button == SDL_BUTTON_LEFT) {
                    current_doa[x][y] = 1;
                } else if (event.button.button == SDL_BUTTON_RIGHT) {
                    current_doa[x][y] = 0;
                }
            } else if (event.type == SDL_KEYDOWN) {
                if (event.key.keysym.scancode == SDL_SCANCODE_SPACE) {
                    pause = !pause;
                }
                else if (event.key.keysym.scancode == SDL_SCANCODE_C) {
                    current_doa = initialize();
                }
                else if (event.key.keysym.scancode == SDL_SCANCODE_R) {
                    current_doa = random_pattern();
                }
            } else if (event.type == SDL_MOUSEMOTION) {
                float mouseX = event.motion.x;
                float mouseY = event.motion.y;
                
                int x = (int) ((width / (float) window_x) * mouseX);
                int y = (int) ((length / (float) window_y) * mouseY);
                
                if (event.motion.state & SDL_BUTTON_LMASK) {
                    current_doa[x][y] = 1;
                } else if (event.motion.state & SDL_BUTTON_RMASK) {
                    current_doa[x][y] = 0;
                }
            }
        }
        
        
        SDL_SetRenderDrawColor(renderer, 0, 0, 0, 255);
        
        SDL_RenderClear(renderer);
        
        float cell_x = window_x / (float)width;
        float cell_y = window_y / (float)length;
        
        for (int x = 0; x < width; x++) {
            for (int y = 0; y < length; y++) {
                if (current_doa[x][y]) {
                    u_int32_t pixel = current_doa[x][y];
                    
                    u_int8_t R = (current_doa[x][y] & MASK_R) >> 24;
                    u_int8_t G = (current_doa[x][y] & MASK_G) >> 16;
                    u_int8_t B = (current_doa[x][y] & MASK_B) >> 8;
                    
                    SDL_SetRenderDrawColor(renderer, R, G, B, 255);
                    
                    SDL_Rect rectangle;
                    rectangle.w = cell_x;
                    rectangle.h = cell_y;
                    rectangle.x = x * cell_x;
                    rectangle.y = y * cell_y;
                    SDL_RenderFillRect(renderer, &rectangle);
                }
            }
        }
        
        
        SDL_RenderPresent(renderer);
        
        if (!pause) {
            std::vector<std::vector<u_int32_t>> neighbours = calculateNeighbours(current_doa);
            std::vector<std::vector<u_int32_t>> next_doa = useRules(current_doa, neighbours);
            
            
            current_doa = next_doa;
        }
        
        //SDL_Delay(100);
    }
    
    SDL_DestroyRenderer(renderer);
    SDL_DestroyWindow(win);
    SDL_Quit();
    
    return 0;
}
