`default_nettype none
`timescale 1ns/1ns

`include "reg_file.sv"
`include "alu.v"

localparam MEMC_IDLE = 2'b00,
  MEMC_BEGIN = 2'b01,
  MEMC_WAIT = 2'b10,
  MEMC_END = 2'b11;

localparam SCH_IDLE = 3'b000,
    SCH_FETCH = 3'b001,
    SCH_DECODE = 3'b010,
    SCH_EXECUTE = 3'b011,
    SCH_MEM = 3'b100,
    SCH_WRITE = 3'b101;

localparam DEC_IDLE = 2'b00,
  DEC_BEGIN = 2'b01,
  DEC_WAIT = 2'b10,
  DEC_END = 2'b11;

localparam EXEC_IDLE = 2'b00,
  EXEC_BEGIN = 2'b01,
  EXEC_WAIT = 2'b10,
  EXEC_END = 2'b11;

localparam 
  OPCODE_L   = 7'b0000011,
  OPCODE_R   = 7'b0110011,
  OPCODE_I   = 7'b0010011,
  OPCODE_S   = 7'b0100011,
  OPCODE_B   = 7'b1100011,
  OPCODE_J   = 7'b1101111,
  OPCODE_U   = 7'b0110111,
  OPCODE_UPC = 7'b0010111
  ;

module memc #(
  parameter ADDR_BITS = 8,
  parameter DATA_BITS = 8
) (
  input wire clk,
  input wire reset,
  // internal memory interface
  input wire req_rw, // r = 0, w = 1
  input wire req_valid,
  output reg req_ready,
  input wire [ADDR_BITS-1:0] req_addr,
  output reg [DATA_BITS-1:0] req_read,
  input wire [DATA_BITS-1:0] req_write,

  // external memory
  output reg [ADDR_BITS-1:0] emem_addr,
  output reg [DATA_BITS-1:0] emem_write,
  input wire [DATA_BITS-1:0] emem_read,
  output reg emem_read_valid,
  input wire emem_read_ready,
  output reg emem_write_valid,
  input wire emem_write_ready,

  output reg [1:0] memc_state
);
always @(posedge clk) begin
  if (reset) begin
    memc_state <= 0;
    req_ready <= 0;
    req_read <= 0;
    emem_addr <= 0;
    emem_write <= 0;
    emem_read_valid <= 0;
    emem_write_valid <= 0;
  end else begin
    case (memc_state)
      MEMC_IDLE: begin
        if (req_valid) begin
          memc_state <= MEMC_BEGIN;
        end
      end
      MEMC_BEGIN: begin
        memc_state <= MEMC_WAIT;
        emem_addr <= req_addr;
        if (req_rw) begin
          // write
          emem_write_valid <= 1;
          emem_write <= req_write;
        end else begin
          // read
          emem_read_valid <= 1;
        end
      end
      MEMC_WAIT: begin
        emem_read_valid <= 0;
        emem_write_valid <= 0;
        if (req_rw == 0 && emem_read_ready) begin
          req_read <= emem_read;
          req_ready <= emem_read_ready;
          memc_state <= MEMC_END;
        end else if (req_rw == 1 && emem_write_ready) begin
          req_ready <= emem_write_ready;
          memc_state <= MEMC_END;
        end
      end
      MEMC_END: begin
        memc_state <= MEMC_IDLE;
        emem_read_valid <= 0;
        emem_write_valid <= 0;
        req_ready <= 0;
      end
    endcase
  end
end
endmodule


module scheduler #(
  parameter ADDR_BITS = 8,
  parameter DATA_BITS = 8
) (
  input wire clk,
  input wire reset,
  output reg [ADDR_BITS-1:0] pc,
  output reg [2:0] scheduler_state,
  input wire [1:0] decoder_state,
  input wire [1:0] executor_state,

  input wire [6:0] opcode,

  output reg mem_req_rw,
  output reg [ADDR_BITS-1:0] mem_req_addr,
  output reg [DATA_BITS-1:0] mem_req_write,
  input wire [DATA_BITS-1:0] mem_req_read,
  output reg mem_req_valid,
  input wire mem_req_ready,

  output reg rfile_we,
  input wire [DATA_BITS-1:0] rfile_rdata0,
  input wire [DATA_BITS-1:0] rfile_rdata1,
  output reg [DATA_BITS-1:0] rfile_wdata0,
  input wire [DATA_BITS-1:0] alu_out,
  input wire [DATA_BITS-1:0] imm,

  input wire mem_write_enable,
  input wire mem_read_enable,
  input wire [2:0] write_bits_pow,

  input wire jump_enable,
  input wire jump_write
);
  reg [ADDR_BITS-1:0] npc;
  always @(posedge clk) begin
    if (reset) begin
      pc <= 0;
      scheduler_state <= 0;

      mem_req_rw <= 0;
      mem_req_addr <= 0;
      mem_req_valid <= 0;
      mem_req_write <= 0;

      rfile_we <= 0;
      rfile_wdata0 <= 0;
      npc <= 0;
    end else begin
      case (scheduler_state) 
        SCH_IDLE: begin
          rfile_we <= 0;

          scheduler_state <= SCH_FETCH;
          mem_req_rw <= 0;
          mem_req_addr <= pc;
          mem_req_valid <= 1;
        end
        SCH_FETCH: begin
          mem_req_valid <= 0;
          if (mem_req_ready) begin
            scheduler_state <= SCH_DECODE;
          end
        end
        SCH_DECODE: begin
          if (decoder_state == DEC_END) begin
            scheduler_state = SCH_EXECUTE;
          end
        end
        SCH_EXECUTE: begin
          if (executor_state == EXEC_END) begin
            scheduler_state <= SCH_MEM;
          end
        end
        SCH_MEM: begin
            // check if decoder decodes MEM instruction
            // use memc if yes
            if (mem_write_enable) begin
              if (mem_req_ready) begin
                mem_req_valid <= 0;
                scheduler_state <= SCH_WRITE;
              end else if (!mem_req_valid) begin
                mem_req_valid <= 1;
                mem_req_addr <= alu_out;
                mem_req_write <= rfile_rdata1 & ((1 << (8 << write_bits_pow)) - 1);
                mem_req_rw <= 1;
              end
            end else if (mem_read_enable) begin
              if (mem_req_ready) begin
                mem_req_valid <= 0;
                scheduler_state <= SCH_WRITE;

                rfile_we <= 1;
                rfile_wdata0 <= mem_req_read;
              end else if (!mem_req_valid) begin
                mem_req_valid <= 1;
                mem_req_addr <= alu_out;
                mem_req_rw <= 0;
              end
            end else begin
              mem_req_valid <= 0;
              scheduler_state <= SCH_WRITE;
            end
        end
        SCH_WRITE: begin
            npc = pc + 1;
            rfile_we <= opcode != OPCODE_S && opcode != OPCODE_L;
            rfile_wdata0 <= jump_write ? npc : alu_out;
            if (jump_enable) begin
              pc <= pc + imm;
            end else begin
              pc <= npc;
            end
            scheduler_state <= SCH_IDLE;
        end
      endcase
    end
  end
endmodule

module decoder #(
  parameter ADDR_BITS = 8,
  parameter DATA_BITS = 8,
  parameter REGF_ADDR_BITS = 5
) (
  input wire clk,
  input wire reset,
  input wire [2:0] scheduler_state,
  input wire [DATA_BITS-1:0] mem_read_data,

  output reg [1:0] decoder_state,

  output reg [6:0] opcode,

  // control signals
  output reg [REGF_ADDR_BITS-1:0] rs1,
  output reg [REGF_ADDR_BITS-1:0] rs2,
  output reg [REGF_ADDR_BITS-1:0] rd,
  output reg [DATA_BITS-1:0] imm,

  // alu control signals
  output reg alu_enable,
  output reg [2:0] alu_opcode,
  output reg alu_inverse,

  output reg write_enable,
  output reg read_enable,
  output reg [2:0] write_bits_pow,

  output reg [2:0] branch_mask
);
  always @(posedge clk) begin
    if (reset) begin
      decoder_state <= 0;
      rs1 <= 0;
      rs2 <= 0;
      rd <= 0;
      alu_enable <= 0;
      alu_opcode <= 0;
      opcode <= 0;
      alu_inverse <= 0;
      write_enable <= 0;
      read_enable <= 0;
      write_bits_pow <= 0;
    end else begin
      case (decoder_state)
        DEC_IDLE: begin
          if (scheduler_state == SCH_DECODE) begin
            decoder_state <= DEC_BEGIN;
          end
        end
        DEC_BEGIN: begin
          decoder_state <= DEC_WAIT;  

          opcode <= mem_read_data[6:0];
          case (mem_read_data[6:0])
            OPCODE_R: begin
              rd <= mem_read_data[11:7];
              rs1 <= mem_read_data[19:15];
              rs2 <= mem_read_data[24:20];

              alu_enable <= 1;
              alu_opcode <= mem_read_data[14:12];
              // alu_inverse funct7 bit
              alu_inverse <= 0;
              write_enable <= 0;
              read_enable <= 0;
            end
            OPCODE_I: begin
              rd <= mem_read_data[11:7];
              rs1 <= mem_read_data[19:15];
              rs2 <= 0;
              // Sign-extend 12-bit immediate to DATA_BITS
              imm <= {{(DATA_BITS-12){mem_read_data[31]}}, mem_read_data[31:20]};

              alu_enable <= 1;
              alu_opcode <= mem_read_data[14:12];
              // alu_inverse funct7 bit?
              alu_inverse <= 0;
              write_enable <= 0;
              read_enable <= 0;
            end
            OPCODE_L: begin
              rd <= mem_read_data[11:7];
              rs1 <= mem_read_data[19:15];
              rs2 <= 0;
              imm <= {{(DATA_BITS-12){mem_read_data[31]}}, mem_read_data[31:20]};

              alu_enable <= 1;
              alu_opcode <= ALU_ADD;
              
              write_enable <= 0;
              read_enable <= 1;
            end
            OPCODE_S: begin
              rd <= 0;
              rs1 <= mem_read_data[19:15];
              rs2 <= mem_read_data[24:20];
              // Sign-extend 12-bit immediate to DATA_BITS
              imm <= {{(DATA_BITS-12){mem_read_data[31]}}, mem_read_data[31:25], mem_read_data[11:7]};

              alu_enable <= 1;
              alu_opcode <= ALU_ADD;
              alu_inverse <= 0;
              write_enable <= 1;
              write_bits_pow <= mem_read_data[14:12];
              read_enable <= 0;
            end
            OPCODE_B: begin
              rd <= 0;
              rs1 <= mem_read_data[19:15];
              rs2 <= mem_read_data[24:20];
              imm <= {{(DATA_BITS-12){mem_read_data[31]}}, mem_read_data[7], mem_read_data[30:25], mem_read_data[11:8], 1'b0};
              branch_mask <= mem_read_data[14:12];

              alu_enable <= 1;
              alu_opcode <= ALU_ADD;
              alu_inverse <= 1;

              write_enable <= 0;
              read_enable <= 0;
            end
            OPCODE_J: begin
              rd <= mem_read_data[11:7];
              rs1 <= 0;
              rs2 <= 0;
              // Sign-extend 21-bit immediate to DATA_BITS
              imm <= {{(DATA_BITS-21){mem_read_data[31]}}, mem_read_data[31], mem_read_data[19:12], mem_read_data[20], mem_read_data[30:21], 1'b0};

              alu_enable <= 0;

              write_enable <= 0;
              read_enable <= 0;
            end
            default: begin
              assert(0);
            end
          endcase
        end
        DEC_WAIT: begin
          decoder_state <= DEC_END;
        end
        DEC_END: begin
          decoder_state <= DEC_IDLE;
        end
      endcase
    end
  end
endmodule

module branch_condition #(
  parameter ADDR_BITS = 8,
  parameter DATA_BITS = 8
) (
  input wire clk,
  input wire reset,

  input wire [6:0] opcode,
  input wire [3:0] znoc,
  input wire [2:0] branch_mask,

  output reg jump_enable,
  output reg jump_write
);
always @(posedge clk) begin
  jump_enable <= 0; 
  case (opcode) 
    OPCODE_J: begin
      jump_enable <= 1;
      jump_write <= 1;
    end
    OPCODE_B: begin
      jump_enable <= branch_mask[0] ^ znoc[3];
      jump_write <= 0;
    end
    default: begin
      jump_enable <= 0;
      jump_write <= 0;
    end
  endcase
end
endmodule

module executor #(
  parameter ADDR_BITS = 8,
  parameter DATA_BITS = 8
) (
  input wire clk,
  input wire reset,

  output reg [1:0] exec_state,
  input wire [2:0] scheduler_state,

  input wire [6:0] opcode,
  output reg [DATA_BITS-1:0] alu_x,
  output reg [DATA_BITS-1:0] alu_y,
  input wire [DATA_BITS-1:0] alu_out,
  input wire [3:0] alu_znoc,

  input wire [DATA_BITS-1:0] rfile_rdata0,
  input wire [DATA_BITS-1:0] rfile_rdata1,
  input wire [DATA_BITS-1:0] imm,
  input wire [2:0] branch_mask,

  input wire [ADDR_BITS-1:0] pc,
  output wire jump_enable,
  output wire jump_write
);
branch_condition #(.ADDR_BITS(ADDR_BITS), .DATA_BITS(DATA_BITS)) bc(
  .clk(clk),
  .reset(reset),

  .opcode(opcode),
  .znoc(alu_znoc),
  .branch_mask(branch_mask),

  .jump_enable(jump_enable),
  .jump_write(jump_write)
);

always @(posedge clk) begin
  if (reset) begin
    exec_state <= 0;
    alu_x <= 0;
    alu_y <= 0;
  end else begin
    case (exec_state)
      EXEC_IDLE: begin
        if (scheduler_state == SCH_EXECUTE) begin
          exec_state <= EXEC_BEGIN;
        end
      end
      EXEC_BEGIN: begin
        exec_state <= EXEC_END;
        case (opcode) 
          OPCODE_R: begin
            alu_x <= rfile_rdata0;
            alu_y <= rfile_rdata1;
          end
          OPCODE_I: begin
            alu_x <= rfile_rdata0;
            alu_y <= imm;
          end
          OPCODE_L: begin
            alu_x <= rfile_rdata0;
            alu_y <= imm;
          end
          OPCODE_S: begin
            alu_x <= rfile_rdata0;
            alu_y <= imm;
          end
          OPCODE_B: begin 
            alu_x <= rfile_rdata0;
            alu_y <= rfile_rdata1;
          end
          OPCODE_J: begin 
          end
        endcase
      end
      EXEC_WAIT: begin
        exec_state <= EXEC_END;
      end
      EXEC_END: begin
        exec_state <= EXEC_IDLE;
      end
    endcase
  end
end

endmodule

module processor #(
    parameter ADDR_BITS = 32,
    parameter DATA_BITS = 32
) (
    input wire clk,
    input wire reset,
    output reg done,

    output reg [ADDR_BITS-1:0] emem_addr,
    output reg [DATA_BITS-1:0] emem_write,
    input wire [DATA_BITS-1:0] emem_read,
    output reg emem_read_valid,
    input wire emem_read_ready,
    output reg emem_write_valid,
    input wire emem_write_ready
);
  // State registers
  reg [2:0] scheduler_state;
  reg [1:0] memc_state;
  reg [ADDR_BITS-1:0] pc;
  reg [1:0] decoder_state;
  reg [1:0] instruction;
  reg [DATA_BITS-1:0] instr_arg0;
  reg [DATA_BITS-1:0] instr_arg1;
  reg [1:0] exec_state;

  // Memory controller interface wires
  wire mem_req_rw;
  wire [ADDR_BITS-1:0] mem_req_addr;
  wire [DATA_BITS-1:0] mem_req_write;
  wire mem_req_valid;
  wire mem_req_ready;
  wire [DATA_BITS-1:0] mem_req_read;

  // Register file interface wires
  wire rfile_we;
  wire [4:0] rfile_waddr0;
  wire [DATA_BITS-1:0] rfile_wdata0;
  wire [4:0] rfile_raddr0;
  wire [4:0] rfile_raddr1;
  wire [DATA_BITS-1:0] rfile_rdata0;
  wire [DATA_BITS-1:0] rfile_rdata1;

  // ALU interface wires
  wire alu_enable;
  wire [2:0] alu_opcode;
  wire alu_inverse;
  wire [DATA_BITS-1:0] alu_x;
  wire [DATA_BITS-1:0] alu_y;
  wire [DATA_BITS-1:0] alu_out;
  wire [3:0] alu_znoc;

  // Decoder output wires
  wire [6:0] decoder_opcode;
  wire [DATA_BITS-1:0] decoder_imm;
  wire [2:0] decoder_branch_mask;
  wire decoder_write_enable;
  wire decoder_read_enable;
  wire [2:0] decoder_write_bits_pow;

  // Executor output wires
  wire executor_jump_enable;
  wire executor_jump_write;

  // ALU instance
  alu #(.DATA_BITS(DATA_BITS)) alu_instance(
    .clk(clk),
    .reset(reset),
    .enable(alu_enable),
    .opcode(alu_opcode),
    .inverse(alu_inverse),
    .x(alu_x),
    .y(alu_y),
    .out(alu_out),
    .znoc(alu_znoc)
  );

  // Memory controller instance
  memc #(.ADDR_BITS(ADDR_BITS), .DATA_BITS(DATA_BITS)) memc_instance(
    .clk(clk),
    .reset(reset),

    .req_rw(mem_req_rw),
    .req_valid(mem_req_valid),
    .req_ready(mem_req_ready),
    .req_addr(mem_req_addr),
    .req_read(mem_req_read),
    .req_write(mem_req_write),

    .emem_addr(emem_addr),
    .emem_write(emem_write),
    .emem_read(emem_read),
    .emem_read_valid(emem_read_valid),
    .emem_read_ready(emem_read_ready),
    .emem_write_valid(emem_write_valid),
    .emem_write_ready(emem_write_ready),

    .memc_state(memc_state)
  );

  // Register file instance
  reg_file #(.DATA_BITS(32), .ADDR_BITS(5)) rfile (
    .clk(clk),
    .reset(reset),
    .we(rfile_we),
    .waddr0(rfile_waddr0),
    .wdata0(rfile_wdata0),
    .raddr0(rfile_raddr0),
    .raddr1(rfile_raddr1),
    .rdata0(rfile_rdata0),
    .rdata1(rfile_rdata1)
  );

  // Scheduler instance
  scheduler #(.ADDR_BITS(ADDR_BITS), .DATA_BITS(DATA_BITS)) scheduler_instance(
    .clk(clk),
    .reset(reset),
    .pc(pc),
    .scheduler_state(scheduler_state),
    .decoder_state(decoder_state),
    .executor_state(exec_state),

    .opcode(decoder_opcode),

    .mem_req_rw(mem_req_rw),
    .mem_req_addr(mem_req_addr),
    .mem_req_write(mem_req_write),
    .mem_req_read(mem_req_read),
    .mem_req_valid(mem_req_valid),
    .mem_req_ready(mem_req_ready),

    .rfile_we(rfile_we),
    .rfile_wdata0(rfile_wdata0),
    .rfile_rdata0(rfile_rdata0),
    .rfile_rdata1(rfile_rdata1),
    .alu_out(alu_out),
    .imm(decoder_imm),

    .mem_write_enable(decoder_write_enable),
    .mem_read_enable(decoder_read_enable),
    .write_bits_pow(decoder_write_bits_pow),

    .jump_enable(executor_jump_enable),
    .jump_write(executor_jump_write)
  );

  // Decoder instance
  decoder #(.ADDR_BITS(ADDR_BITS), .DATA_BITS(DATA_BITS)) decoder_instance(
    .clk(clk),
    .reset(reset),
    .scheduler_state(scheduler_state),

    .mem_read_data(mem_req_read),

    .decoder_state(decoder_state),

    .opcode(decoder_opcode),

    .rs1(rfile_raddr0),
    .rs2(rfile_raddr1),
    .rd(rfile_waddr0),
    .imm(decoder_imm),

    .alu_enable(alu_enable),
    .alu_opcode(alu_opcode),
    .alu_inverse(alu_inverse),

    .write_enable(decoder_write_enable),
    .read_enable(decoder_read_enable),
    .write_bits_pow(decoder_write_bits_pow),

    .branch_mask(decoder_branch_mask)
  );

  // Executor instance
  executor #(.ADDR_BITS(ADDR_BITS), .DATA_BITS(DATA_BITS)) executor_instance(
    .clk(clk),
    .reset(reset),
    .exec_state(exec_state),
    .scheduler_state(scheduler_state),

    .opcode(decoder_opcode),

    .alu_x(alu_x),
    .alu_y(alu_y),
    .alu_out(alu_out),
    .alu_znoc(alu_znoc),

    .rfile_rdata0(rfile_rdata0),
    .rfile_rdata1(rfile_rdata1),
    .imm(decoder_imm),
    .branch_mask(decoder_branch_mask),

    .pc(pc),
    .jump_enable(executor_jump_enable),
    .jump_write(executor_jump_write)
  );

endmodule

// TODO:
// - load from memory to reg
// - conditional jumps
