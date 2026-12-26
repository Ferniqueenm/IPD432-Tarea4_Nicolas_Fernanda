`timescale 1ns / 1ps

module FSM_command_ctrl (
    input  logic        clk,
    input  logic        rst,
    input  logic [7:0]  rx_data,
    input  logic        rx_ready,
    input  logic        write_done,
    input  logic        read_done,
    input  logic        proc_done,
    input  logic        proc_tx_done,
    input  logic        nak_tx_done,

    output logic        start_write,
    output logic        start_read,
    output logic        write_rx_enable,
    output logic        ack,
    output logic        bram_sel,
    output logic [10:0] vector_length,
    output logic        start_proc,
    output logic [7:0]  proc_op,
    output logic        proc_error
);

    localparam logic [7:0] CMD_WRITE = 8'h01;
    localparam logic [7:0] CMD_READ  = 8'h02;
    localparam logic [7:0] CMD_EUC_DIST = 8'h13;

    localparam logic [7:0] CMD_DOT_PROD = 8'h14;
    localparam logic [7:0] BRAM_A    = 8'h00;
    localparam logic [7:0] BRAM_B    = 8'h01;

    typedef enum logic [3:0] {
        IDLE,
        GET_BRAM,
        GET_LEN_H,
        GET_LEN_L,
        START_WRITE,
        WAIT_WRITE,
        START_ACK,
        WAIT_ACK,
        START_READ,
        WAIT_READ,
        START_PROC,
        WAIT_PROC,
        PROC_ERROR,
        WAIT_NAK
    } state_t;

    state_t state, state_next;
    logic [7:0] command_reg;
    logic [7:0] length_high;
    logic [10:0] length_A;
    logic [10:0] length_B;
    logic cmd_v, cmd_inv, bram_val, bram_inv, cmd_w, cmd_r, cmd_proc;
    logic proc_done_seen, proc_tx_done_seen;

    always_ff @(posedge clk) begin
        if (rst || state == IDLE || state == START_PROC) begin
            proc_done_seen <= 1'b0;
            proc_tx_done_seen <= 1'b0;
        end else if (state == WAIT_PROC) begin
            if (proc_done) proc_done_seen <= 1'b1;
            if (proc_tx_done) proc_tx_done_seen <= 1'b1;
        end
    end

    assign cmd_proc = (rx_data == CMD_EUC_DIST) || (rx_data == CMD_DOT_PROD);
    assign cmd_v    = (rx_data == CMD_WRITE) || (rx_data == CMD_READ) || cmd_proc;
    assign cmd_inv  = !cmd_v;
    assign bram_val = (rx_data == BRAM_A) || (rx_data == BRAM_B);
    assign bram_inv = !bram_val;
    assign cmd_w    = (command_reg == CMD_WRITE);
    assign cmd_r    = (command_reg == CMD_READ);

    always_ff @(posedge clk) begin
        if (rst) begin
            state         <= IDLE;
            command_reg   <= 8'h00;
            length_high   <= 8'h00;
            bram_sel      <= 1'b0;
            vector_length <= 11'd0;
            length_A      <= 11'd0;
            length_B      <= 11'd0;
            proc_op       <= 8'h00;
        end else begin
            state <= state_next;

            case (state)
                IDLE: begin
                    if (rx_ready && cmd_v)
                        command_reg <= rx_data;
                    if (rx_ready && cmd_proc)
                        proc_op <= rx_data;
                end
                GET_BRAM: begin
                    if (rx_ready && bram_val) begin
                        bram_sel <= rx_data[0];

                        if (cmd_r)
                            vector_length <= rx_data[0] ? length_B : length_A;
                    end
                end
                GET_LEN_H: begin
                    if (rx_ready)
                        length_high <= rx_data;
                end
                GET_LEN_L: begin

                    if (rx_ready)
                        vector_length <= {length_high[2:0], rx_data};
                end
                WAIT_WRITE: begin

                    if (write_done) begin
                        if (bram_sel)
                            length_B <= vector_length;
                        else
                            length_A <= vector_length;
                    end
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
                if (!rx_ready || cmd_inv)
                    state_next = IDLE;
                else if (cmd_proc) begin
                    if (length_A == 11'd1024 && length_B == 11'd1024)
                        state_next = START_PROC;
                    else
                        state_next = PROC_ERROR;
                end
                else
                    state_next = GET_BRAM;
            end
            GET_BRAM: begin
                if (rx_ready) begin
                    if (bram_inv)
                        state_next = IDLE;
                    else if (cmd_w)
                        state_next = GET_LEN_H;
                    else if (cmd_r)
                        state_next = START_READ;
                    else
                        state_next = IDLE;
                end
            end
            GET_LEN_H: begin
                if (rx_ready)
                    state_next = GET_LEN_L;
            end
            GET_LEN_L: begin
                if (rx_ready)
                    state_next = START_WRITE;
            end
            START_WRITE: state_next = WAIT_WRITE;
            WAIT_WRITE: begin
                if (write_done)
                    state_next = START_ACK;
            end
            START_ACK: state_next = WAIT_ACK;
            WAIT_ACK:  state_next = IDLE;
            START_READ: state_next = WAIT_READ;
            WAIT_READ: begin
                if (read_done)
                    state_next = IDLE;
            end
            START_PROC: state_next = WAIT_PROC;
            WAIT_PROC: begin
                if ((proc_done_seen || proc_done) &&
                    (proc_tx_done_seen || proc_tx_done))
                    state_next = IDLE;
            end
            PROC_ERROR: state_next = nak_tx_done ? IDLE : WAIT_NAK;
            WAIT_NAK: begin
                if (nak_tx_done)
                    state_next = IDLE;
            end
            default: state_next = IDLE;
        endcase
    end

    always_comb begin
        start_write     = 1'b0;
        start_read      = 1'b0;
        write_rx_enable = 1'b0;
        ack             = 1'b0;
        start_proc      = 1'b0;
        proc_error      = 1'b0;

        case (state)
            START_WRITE: start_write     = 1'b1;
            WAIT_WRITE:  write_rx_enable = 1'b1;
            WAIT_ACK:    ack             = 1'b1;
            START_PROC:  start_proc      = 1'b1;
            PROC_ERROR:  proc_error      = 1'b1;
            START_READ:  start_read      = 1'b1;
            default: begin

            end
        endcase
    end
endmodule
