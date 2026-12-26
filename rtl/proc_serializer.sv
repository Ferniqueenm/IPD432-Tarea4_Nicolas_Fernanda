`timescale 1ns / 1ps

module proc_serializer (
    input  logic        clk,
    input  logic        rst,
    input  logic        start_proc,
    input  logic [7:0]  proc_op,
    input  logic [31:0] result_data,
    input  logic        result_valid,
    output logic        result_ready,
    input  logic        result_last,
    output logic [7:0]  tx_data,
    output logic        tx_valid,
    input  logic        tx_ready,
    input  logic        tx_byte_done,
    output logic        proc_tx_done,
    output logic        protocol_error
);
    typedef enum logic [3:0] {
        IDLE, SEND_LEN_H, WAIT_LEN_H, SEND_LEN_L, WAIT_LEN_L,
        GET_RESULT, SEND_HIGH, WAIT_HIGH, SEND_LOW, WAIT_LOW, DONE,
        SEND_SCALAR, WAIT_SCALAR
    } state_t;
    state_t state, state_next;
    logic [31:0] result_reg;
    logic [10:0] element_count;
    logic scalar_mode;
    logic [7:0] op_reg;
    logic [1:0] byte_index;

    always_ff @(posedge clk) begin
        if (rst) begin
            state <= IDLE;
            result_reg <= 32'd0;
            element_count <= 11'd0;
            protocol_error <= 1'b0;
            scalar_mode <= 1'b0;
            op_reg <= 8'd0;
            byte_index <= 2'd0;
        end else begin
            state <= state_next;
            if (state == IDLE && start_proc) begin
                element_count <= 11'd0;
                protocol_error <= 1'b0;
                scalar_mode <= (proc_op == 8'h12 || proc_op == 8'h13 || proc_op == 8'h14);
                op_reg <= proc_op;
                byte_index <= 2'd0;
            end
            if (result_valid && result_ready) begin
                result_reg <= result_data;

                if (scalar_mode) begin
                    if (result_last != 1'b1) protocol_error <= 1'b1;
                end else begin
                    if (result_last != (element_count == 11'd1023) ||
                        result_data[31:12] != 20'd0 ||
                        (op_reg == 8'h11 && result_data[11]))
                        protocol_error <= 1'b1;
                end
            end
            if (state == WAIT_LOW && tx_byte_done && element_count < 11'd1023)
                element_count <= element_count + 11'd1;
            if (state == WAIT_SCALAR && tx_byte_done && byte_index < 2'd3)
                byte_index <= byte_index + 2'd1;
        end
    end

    always_comb begin
        state_next = state;
        case (state)
            IDLE:       if (start_proc) state_next = SEND_LEN_H;
            SEND_LEN_H: if (tx_ready) state_next = WAIT_LEN_H;
            WAIT_LEN_H: if (tx_byte_done) state_next = SEND_LEN_L;
            SEND_LEN_L: if (tx_ready) state_next = WAIT_LEN_L;
            WAIT_LEN_L: if (tx_byte_done) state_next = GET_RESULT;
            GET_RESULT: if (result_valid) state_next = scalar_mode ? SEND_SCALAR : SEND_HIGH;
            SEND_HIGH:  if (tx_ready) state_next = WAIT_HIGH;
            WAIT_HIGH:  if (tx_byte_done) state_next = SEND_LOW;
            SEND_LOW:   if (tx_ready) state_next = WAIT_LOW;
            WAIT_LOW: begin
                if (tx_byte_done)
                    state_next = (element_count == 11'd1023) ? DONE : GET_RESULT;
            end
            DONE: state_next = IDLE;
            SEND_SCALAR: if (tx_ready) state_next = WAIT_SCALAR;
            WAIT_SCALAR: if (tx_byte_done)
                state_next = (byte_index == 2'd3) ? DONE : SEND_SCALAR;
            default: state_next = IDLE;
        endcase
    end

    always_comb begin
        result_ready = 1'b0;
        tx_data = 8'd0;
        tx_valid = 1'b0;
        proc_tx_done = 1'b0;
        if (!rst) begin
            case (state)
                SEND_LEN_H: begin tx_valid = 1'b1; tx_data = scalar_mode ? 8'h00 : 8'h04; end
                SEND_LEN_L: begin tx_valid = 1'b1; tx_data = scalar_mode ? 8'h01 : 8'h00; end
                GET_RESULT: result_ready = 1'b1;
                SEND_HIGH: begin
                    tx_valid = 1'b1;
                    tx_data = {4'd0, result_reg[11:8]};
                end
                SEND_LOW: begin tx_valid = 1'b1; tx_data = result_reg[7:0]; end
                SEND_SCALAR: begin
                    tx_valid = 1'b1;
                    case (byte_index)
                        2'd0: tx_data = result_reg[31:24];
                        2'd1: tx_data = result_reg[23:16];
                        2'd2: tx_data = result_reg[15:8];
                        default: tx_data = result_reg[7:0];
                    endcase
                end
                DONE: proc_tx_done = 1'b1;
                default: begin end
            endcase
        end
    end
endmodule
