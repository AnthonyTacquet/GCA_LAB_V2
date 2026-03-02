/* 
 * Code snippet for importing / exporting image data.
 * 
 * To convert an image to a pixel map, run `convert <name>.<extension> <name>.ppm
 * 
 */
#include <cstdint>      // Data types
#include <iostream>     // File operations
#include <fstream>

// #define M 512       // Lenna width
// #define N 512       // Lenna height
#define M 960       // VR width
#define N 1280       // VR height
#define C 3         // Colors
#define OFFSET 16   // Header length

__global__ void invert(uint8_t *a, uint8_t *r, int n) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;
    //int strides = n / 1024;;
    int strides = n / (blockDim.x * gridDim.x);

    for (int i = 0; i < strides; i++) {
        int array_index = idx + (i * blockDim.x);

        if (array_index < n) {
            // Lazy fuck the edge cases for the first two and last two pixels
            r[array_index] = 255 - a[array_index];
        }
    }
}

uint8_t* get_image_array(void){
    /*
     * Get the data of an (RGB) image as a 1D array.
     * 
     * Returns: Flattened image array.
     * 
     * Noets:
     *  - Images data is flattened per color, column, row.
     *  - The first 3 data elements are the RGB components
     *  - The first 3*M data elements represent the firts row of the image
     *  - For example, r_{0,0}, g_{0,0}, b_{0,0}, ..., b_{0,M}, r_{1,0}, ..., b_{b,M}, ..., b_{N,M}
     * 
     */        
    // Try opening the file
    FILE *imageFile;
    imageFile=fopen("./anna.ppm","rb");
    if(imageFile==NULL){
        perror("ERROR: Cannot open output file");
        exit(EXIT_FAILURE);
    }
    
    // Initialize empty image array
    uint8_t* image_array = (uint8_t*)malloc(M*N*C*sizeof(uint8_t)+OFFSET);
    
    // Read the image
    fread(image_array, sizeof(uint8_t), M*N*C*sizeof(uint8_t)+OFFSET, imageFile);
    
    // Close the file
    fclose(imageFile);
        
    // Move the starting pointer and return the flattened image array
    return image_array + OFFSET;
}

void save_image_array(uint8_t* image_array){
    /*
     * Save the data of an (RGB) image as a pixel map.
     * 
     * Parameters:
     *  - param1: The data of an (RGB) image as a 1D array
     * 
     */            
    // Try opening the file
    FILE *imageFile;
    imageFile=fopen("./output_image_1.ppm","wb");
    if(imageFile==NULL){
        perror("ERROR: Cannot open output file");
        exit(EXIT_FAILURE);
    }
    
    // Configure the file
    fprintf(imageFile,"P6\n");               // P6 filetype
    fprintf(imageFile,"%d %d\n", M, N);      // dimensions
    fprintf(imageFile,"255\n");              // Max pixel
    
    // Write the image
    fwrite(image_array, 1, M*N*C, imageFile);
    
    // Close the file
    fclose(imageFile);
}

void write_to_csv(std::ofstream &csv_file, int blocks, int threads, int strides, float ms) {
    csv_file << blocks << "," << threads << "," << strides << "," << ms << "\n";
}

void measure(uint8_t *d_a, uint8_t *d_r, std::ofstream &csv_file) {
    int MAX_BLOCKS = 80;
    int COUNT = 5;
    int thread_sizes[4] = {16, 32, 48, 1024};
    csv_file << "blocks,threads,strides,duration\n";


    // Run function once before timing
    invert<<<1, 1024>>>(d_a, d_r, M*N*C);   

    for (int j = 0; j < 4; j++) {
        int THREADS = thread_sizes[j];

        for (int BLOCKS = 1; BLOCKS <= MAX_BLOCKS; BLOCKS++) {
            float total_ms = 0;

            // take an average
            for (int i = 0; i < COUNT; i++) {
                // Start Timing
                cudaEvent_t start_cuda, stop_cuda;
                cudaEventCreate(&start_cuda);
                cudaEventCreate(&stop_cuda);
                cudaEventRecord(start_cuda);

                // Run the Device code
                invert<<<BLOCKS, THREADS>>>(d_a, d_r, M*N*C);

                // Stop timing
                cudaEventRecord(stop_cuda);
                cudaEventSynchronize(stop_cuda);
                float ms;
                cudaEventElapsedTime(&ms, start_cuda, stop_cuda);

                total_ms += ms;
            }

            float avg_ms = total_ms / COUNT;
            int strides = (M*N*C) / (BLOCKS * THREADS);

            write_to_csv(csv_file, BLOCKS, THREADS, strides, avg_ms);
            std::cout << "Avg duration for " << BLOCKS << " blocks, " << THREADS << " threads and equals " << strides << " strides: " << avg_ms << " ms" << std::endl;
        }
    }
}


void measure_warp(uint8_t *d_a, uint8_t *d_r, std::ofstream &csv_file) {
    int MAX_BLOCKS = 80;
    int COUNT = 5;

    // Run function once before timing
    invert<<<1, 1024>>>(d_a, d_r, M*N*C);   

    csv_file << "blocks,threads,duration\n";

    int threads_1 = 32; // One warp
    int threads_2 = 16; // Half a warp
    int blocks_1 = 1;
    int blocks_2 = 2;

    for (int j = 0; j < 15; j++) {
        float total_ms_1 = 0;
        float total_ms_2 = 0;

        std::cout << "Total amount of used threads (1):" << (threads_1 * blocks_1) << " (2): " << (threads_2 * blocks_2) << std::endl;

        // take an average
        for (int i = 0; i < COUNT; i++) {
            // Start Timing
            cudaEvent_t start_cuda, stop_cuda;
            cudaEventCreate(&start_cuda);
            cudaEventCreate(&stop_cuda);
            cudaEventRecord(start_cuda);

            // Run the Device code
            invert<<<blocks_1, threads_1>>>(d_a, d_r, M*N*C);

            // Stop timing
            cudaEventRecord(stop_cuda);
            cudaEventSynchronize(stop_cuda);
            float ms;
            cudaEventElapsedTime(&ms, start_cuda, stop_cuda);

            total_ms_1 += ms;
        }

        // take an average
        for (int i = 0; i < COUNT; i++) {
            // Start Timing
            cudaEvent_t start_cuda, stop_cuda;
            cudaEventCreate(&start_cuda);
            cudaEventCreate(&stop_cuda);
            cudaEventRecord(start_cuda);

            // Run the Device code
            invert<<<blocks_2, threads_2>>>(d_a, d_r, M*N*C);

            // Stop timing
            cudaEventRecord(stop_cuda);
            cudaEventSynchronize(stop_cuda);
            float ms;
            cudaEventElapsedTime(&ms, start_cuda, stop_cuda);

            total_ms_2 += ms;
        }

        float avg_ms_1 = total_ms_1 / COUNT;
        float avg_ms_2 = total_ms_2 / COUNT;

        write_to_csv(csv_file, blocks_1, threads_1, (M*N*C) / (blocks_1 * threads_1), avg_ms_1);
        write_to_csv(csv_file, blocks_2, threads_2, (M*N*C) / (blocks_2 * threads_2), avg_ms_2);
        std::cout << "(1) Avg duration for " << blocks_1 << " blocks, " << threads_1 << " threads and equals " << avg_ms_1 << " ms" << std::endl;
        std::cout << "(2) Avg duration for " << blocks_2 << " blocks, " << threads_2 << " threads and equals " << avg_ms_2 << " ms" << std::endl;

        if (threads_1 >= 1024){
            blocks_1 = blocks_1 * 2;
        } else {
            threads_1 = threads_1 * 2;
        }
        blocks_2 = blocks_2 * 2;
    }
}

int main (void) {
    uint8_t *d_a, *d_r;

    // Init csv
    std::ofstream csv_file("data_ses3_1.csv");

    // Read the image
    uint8_t* image_array = get_image_array();
    
    // Allocate output
    uint8_t* new_image_array = (uint8_t*)malloc(M*N*C);

    // Allocate Device memory
    cudaMalloc((void**)&d_a, M*N*C * sizeof(uint8_t));
    cudaMalloc((void**)&d_r, M*N*C * sizeof(uint8_t));

    // Change order of RGB values into new array, copy to Device memory
    cudaMemcpy(d_a, image_array, M*N*C * sizeof(uint8_t), cudaMemcpyHostToDevice);

    measure_warp(d_a, d_r, csv_file);

    cudaMemcpy(new_image_array, d_r, M*N*C * sizeof(uint8_t), cudaMemcpyDeviceToHost);

    // Save the image
    save_image_array(new_image_array);

    cudaFree(d_a);
    cudaFree(d_r);

    csv_file.close();
    
    return 0;
}
