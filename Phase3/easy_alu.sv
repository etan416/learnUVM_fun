`timescale 1ns / 1ps

module easy_alu (
    input  logic [7:0] x,
    input  logic [7:0] y,
    input  logic [1:0] op,
    output logic [7:0] result
);
    always_comb begin
        case (op)
            2'b00:   result = x + y;
            2'b01:   result = x - y;
            default: result = 8'h00;
        endcase
    end
endmodule
