`timescale 1ns / 1ps

module FSM_read (
    input  logic        clk,
    input  logic        rst,
    input  logic        start_read,
    input  logic [10:0] vector_length,
    input  logic [10:0] bram_dout,
    input  logic        tx_ready,
    input  logic        tx_busy,

    output logic [9:0]  bram_addr,
    output logic        bram_en,
    output logic [7:0]  tx_data,
    output logic        tx_valid,
    output logic        read_done
);

    typedef enum logic [3:0] {
        IDLE,
        SEND_LEN_H,
        SEND_LEN_L,
        SET_ADDR,
        WAIT_BRAM_1,
        WAIT_BRAM_2,
        CAPTURE_DATA,
        SEND_DATA_H,
        SEND_DATA_L,
        NEXT_ELEMENT,
        WAIT_TX_END,
        DONE
    } state_t;

    state_t state, state_next;
    logic [10:0] length_reg;
    logic [10:0] element_count;
    logic [10:0] data_reg;
    logic last_tx_seen_busy;

    always_ff @(posedge clk) begin
        if (rst) begin
            state             <= IDLE;
            length_reg        <= 11'd0;
            element_count     <= 11'd0;
            data_reg          <= 11'd0;
            last_tx_seen_busy <= 1'b0;
        end else begin
            state <= state_next;
            case (state)
                IDLE: begin
                    if (start_read) begin
                        length_reg        <= vector_length;
                        element_count     <= 11'd0;
                        last_tx_seen_busy <= 1'b0;
                    end
                end
                SEND_LEN_L: begin

                    if (tx_ready && length_reg == 11'd0)
                        last_tx_seen_busy <= 1'b0;
                end
                CAPTURE_DATA: data_reg <= bram_dout;
                SEND_DATA_L: begin
                    if (tx_ready && (element_count + 11'd1) == length_reg)
                        last_tx_seen_busy <= 1'b0;
                end
                NEXT_ELEMENT: begin
                    if ((element_count + 11'd1) < length_reg)
                        element_count <= element_count + 11'd1;
                    else if (tx_busy)
                        last_tx_seen_busy <= 1'b1;
                end
                WAIT_TX_END: begin

                    if (tx_busy)
                        last_tx_seen_busy <= 1'b1;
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
                if (start_read)
                    state_next = SEND_LEN_H;
            end
            SEND_LEN_H: begin
                if (tx_ready)
                    state_next = SEND_LEN_L;
            end
            SEND_LEN_L: begin
                if (tx_ready) begin
                    if (length_reg == 11'd0)
                        state_next = WAIT_TX_END;
                    else
                        state_next = SET_ADDR;
                end
            end
            SET_ADDR:     state_next = WAIT_BRAM_1;
            WAIT_BRAM_1:  state_next = WAIT_BRAM_2;
            WAIT_BRAM_2:  state_next = CAPTURE_DATA;
            CAPTURE_DATA: state_next = SEND_DATA_H;
            SEND_DATA_H: begin
                if (tx_ready)
                    state_next = SEND_DATA_L;
            end
            SEND_DATA_L: begin
                if (tx_ready)
                    state_next = NEXT_ELEMENT;
            end
            NEXT_ELEMENT: begin
                if ((element_count + 11'd1) < length_reg)
                    state_next = SET_ADDR;
                else
                    state_next = WAIT_TX_END;
            end
            WAIT_TX_END: begin
                if (last_tx_seen_busy && !tx_busy)
                    state_next = DONE;
            end
            DONE: state_next = IDLE;
            default: state_next = IDLE;
        endcase
    end

    always_comb begin
        bram_addr = element_count[9:0];
        bram_en   = 1'b0;
        tx_data   = 8'h00;
        tx_valid  = 1'b0;
        read_done = 1'b0;
        case (state)
            SEND_LEN_H: begin
                tx_valid = 1'b1;
                tx_data  = {5'd0, length_reg[10:8]};
            end
            SEND_LEN_L: begin
                tx_valid = 1'b1;
                tx_data  = length_reg[7:0];
            end
            SET_ADDR, WAIT_BRAM_1, WAIT_BRAM_2: bram_en = 1'b1;
            SEND_DATA_H: begin
                tx_valid = 1'b1;
                tx_data  = {5'd0, data_reg[10:8]};
            end
            SEND_DATA_L: begin
                tx_valid = 1'b1;
                tx_data  = data_reg[7:0];
            end
            DONE: read_done = 1'b1;
            default: begin

            end
        endcase
    end
endmodule
