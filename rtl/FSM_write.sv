`timescale 1ns / 1ps

module FSM_write (
    input  logic        clk,
    input  logic        rst,
    input  logic        start_write,
    input  logic        write_rx_enable,
    input  logic        rx_ready,
    input  logic [7:0]  rx_data,
    input  logic [10:0] vector_length,

    output logic [9:0]  bram_addr,
    output logic [10:0] bram_din,
    output logic        bram_we,
    output logic        write_done
);

    typedef enum logic [2:0] {
        IDLE,
        WAIT_HIGH,
        WAIT_LOW,
        WRITE_BRAM,
        DONE
    } state_t;

    state_t state, state_next;
    logic [2:0] high_reg;
    logic [10:0] data_reg;
    logic [10:0] element_count;
    logic byte_v;

    assign byte_v = rx_ready && write_rx_enable;

    always_ff @(posedge clk) begin
        if (rst) begin
            state         <= IDLE;
            high_reg      <= 3'd0;
            data_reg      <= 11'd0;
            element_count <= 11'd0;
        end else begin
            state <= state_next;

            case (state)
                IDLE: begin
                    if (start_write)
                        element_count <= 11'd0;
                end
                WAIT_HIGH: begin
                    if (byte_v)
                        high_reg <= rx_data[2:0];
                end
                WAIT_LOW: begin
                    if (byte_v)
                        data_reg <= {high_reg, rx_data};
                end
                WRITE_BRAM: begin

                    element_count <= element_count + 11'd1;
                end
                default: begin

                end
            endcase
        end
    end

    always_comb begin
        state_next = state;
        case (state)
            IDLE: begin
                if (start_write)
                    state_next = WAIT_HIGH;
            end
            WAIT_HIGH: begin
                if (byte_v)
                    state_next = WAIT_LOW;
            end
            WAIT_LOW: begin
                if (byte_v)
                    state_next = WRITE_BRAM;
            end
            WRITE_BRAM: begin
                if ((element_count + 11'd1) < vector_length)
                    state_next = WAIT_HIGH;
                else

                    state_next = DONE;
            end
            DONE: state_next = IDLE;
            default: state_next = IDLE;
        endcase
    end

    always_comb begin
        bram_addr  = element_count[9:0];
        bram_din   = data_reg;
        bram_we    = 1'b0;
        write_done = 1'b0;
        case (state)
            WRITE_BRAM: bram_we    = 1'b1;
            DONE:       write_done = 1'b1;
            default: begin
            end
        endcase
    end
endmodule
