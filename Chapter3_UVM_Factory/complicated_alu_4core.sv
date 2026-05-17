`timescale 1ns / 1ps

module complicated_alu_4core (
    input  logic [7:0] x[4],
    input  logic [7:0] y[4],
    input  logic [1:0] op[4],
    output logic [7:0] result[4]
);
    genvar i;
    generate
        for (i = 0; i < 4; i++) begin : core
            complicated_alu u_alu (
                .x      (x[i]),
                .y      (y[i]),
                .op     (op[i]),
                .result (result[i])
            );
        end
    endgenerate
endmodule
