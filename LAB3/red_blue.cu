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
#define MAX_THREADS_PER_BLOCK 1024

__global__ void invert(uint8_t *a, uint8_t *r, int n) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;
    int strides = n / (blockDim.x * gridDim.x);

    for (int i = 0; i < strides; i++) {
        int array_index = idx + (i * blockDim.x);

        if (array_index > 2 && array_index < (n / 3) - 2) {
            r[array_index] = 0.1*a[array_index - 2] +  0.25 * a[array_index - 1] + 0.5 * a[array_index] + 0.25 * a[array_index + 1] + 0.1 * a[array_index + 2];
        } else {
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
    imageFile=fopen("./images/red_blue.ppm","rb");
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
    imageFile=fopen("./images/output_red_blue.ppm","wb");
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

void order_rgb(uint8_t* input, uint8_t* output, int n) {
    for (int i = 0; i < n / 3; i++) {
        output[i] = input[i * 3];       
        output[(n / 3) + i] = input[i * 3 + 1];   
        output[2 * (n / 3) + i] = input[i * 3 + 2];   
    }
}


void reorder_rgb(uint8_t* input, uint8_t* output, int n) {
    for (int i = 0; i < n / 3; i++) {
        output[i * 3] = input[i];
        output[i * 3 + 1] = input[(n / 3) + i];
        output[i * 3 + 2] = input[2 * (n / 3) + i];
    }
}

void write_to_csv(std::ofstream &csv_file, int blocks, int threads, int strides, float ms) {
    csv_file << blocks << "," << threads << "," << strides << "," << ms << "\n";
}

void measure(uint8_t *d_a, uint8_t *d_r, std::ofstream &csv_file) {
    int MAX_BLOCKS = 80;
    int COUNT = 5;
    int thread_sizes[4] = {16, 32, 48, 1024};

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

int main (void) {
    uint8_t *d_a, *d_r;

    // Init csv
    std::ofstream csv_file("data_red_blue.csv");
    csv_file << "blocks,threads,strides,duration\n";

    // Read the image
    uint8_t* image_array = get_image_array();
    
    // Allocate output
    uint8_t* new_image_array = (uint8_t*)malloc(M*N*C);
    uint8_t* tmp = (uint8_t*)malloc(M*N*C);

    // Allocate Device memory
    cudaMalloc((void**)&d_a, M*N*C * sizeof(uint8_t));
    cudaMalloc((void**)&d_r, M*N*C * sizeof(uint8_t));

    // Change order of RGB values into new array, copy to Device memory
    order_rgb(image_array, tmp, N*M*C);
    cudaMemcpy(d_a, tmp, M*N*C * sizeof(uint8_t), cudaMemcpyHostToDevice);

    measure(d_a, d_r, csv_file);

    cudaMemcpy(tmp, d_r, M*N*C * sizeof(uint8_t), cudaMemcpyDeviceToHost);

    // Reorder the the array back to it's original layout
    reorder_rgb(tmp, new_image_array, N*M*C);

    // Save the image
    save_image_array(new_image_array);

    cudaFree(d_a);
    cudaFree(d_r);

    csv_file.close();
    
    return 0;
}
