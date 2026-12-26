`timescale 1ns / 1ps

module send_TX (
    input  logic       clk,
    input  logic       rst,
    input  logic       ack,
    input  logic       proc_error,
    input  logic       read_tx_valid,
    input  logic [7:0] read_tx_data,
    input  logic       proc_tx_valid,
    input  logic [7:0] proc_tx_data,
    input  logic       uart_tx_busy,

    output logic       read_tx_ready,
    output logic       read_tx_idle,
    output logic       proc_tx_ready,
    output logic       tx_byte_done,
    output logic       proc_byte_done,
    output logic       nak_tx_done,
    output logic       uart_tx_start,
    output logic [7:0] uart_tx_data
);

    typedef enum logic [1:0] {
        IDLE,
        SEND_BYTE,
        WAIT_BUSY,
        WAIT_DONE
    } state_t;

    state_t state, state_next;
    logic [7:0] tx_data_reg;
    logic ack_pending;
    logic nak_pending;
    typedef enum logic [1:0] {SRC_ACK, SRC_NAK, SRC_READ, SRC_PROC} source_t;
    source_t source_reg;
    logic take_ack, take_nak;

    assign take_ack = !rst && state == IDLE && !uart_tx_busy && (ack_pending || ack);
    assign take_nak = !rst && state == IDLE && !uart_tx_busy &&
                      !(ack_pending || ack) && (nak_pending || proc_error);

    assign tx_byte_done = !rst && state == WAIT_DONE && !uart_tx_busy;
    assign proc_byte_done = tx_byte_done && source_reg == SRC_PROC;
    assign nak_tx_done = tx_byte_done && source_reg == SRC_NAK;

    always_ff @(posedge clk) begin
        if (rst) begin
            state       <= IDLE;
            tx_data_reg <= 8'h00;
            ack_pending <= 1'b0;
            nak_pending <= 1'b0;
            source_reg  <= SRC_ACK;
        end else begin
            state <= state_next;

            if (take_ack)
                ack_pending <= ack_pending && ack;
            else if (ack)
                ack_pending <= 1'b1;
            if (take_nak)
                nak_pending <= nak_pending && proc_error;
            else if (proc_error)
                nak_pending <= 1'b1;

            if (state == IDLE && !uart_tx_busy) begin
                if (take_ack) begin
                    tx_data_reg <= 8'h06;
                    source_reg <= SRC_ACK;
                end else if (take_nak) begin
                    tx_data_reg <= 8'h15;
                    source_reg <= SRC_NAK;
                end else if (read_tx_valid && read_tx_ready) begin
                    tx_data_reg <= read_tx_data;
                    source_reg <= SRC_READ;
                end else if (proc_tx_valid && proc_tx_ready) begin
                    tx_data_reg <= proc_tx_data;
                    source_reg <= SRC_PROC;
                end
            end
        end
    end

    always_comb begin
        state_next = state;
        case (state)
            IDLE: begin
                if (!uart_tx_busy) begin
                    if (take_ack || take_nak)
                        state_next = SEND_BYTE;
                    else if (read_tx_valid && read_tx_ready)
                        state_next = SEND_BYTE;
                    else if (proc_tx_valid && proc_tx_ready)
                        state_next = SEND_BYTE;
                end
            end
            SEND_BYTE: state_next = WAIT_BUSY;
            WAIT_BUSY: begin
                if (uart_tx_busy)
                    state_next = WAIT_DONE;
            end
            WAIT_DONE: begin
                if (!uart_tx_busy)
                    state_next = IDLE;
            end
            default: state_next = IDLE;
        endcase
    end

    always_comb begin
        uart_tx_data  = tx_data_reg;
        uart_tx_start = 1'b0;
        read_tx_ready = 1'b0;
        read_tx_idle  = 1'b0;
        proc_tx_ready = 1'b0;

        case (state)
            IDLE: begin
                read_tx_ready = !rst && !uart_tx_busy && !ack_pending && !ack &&
                                !nak_pending && !proc_error;
                proc_tx_ready = read_tx_ready && !read_tx_valid;
                read_tx_idle = read_tx_ready && !read_tx_valid && !proc_tx_valid;
            end
            SEND_BYTE: uart_tx_start = !rst;
            default: begin

            end
        endcase
    end
endmodule
