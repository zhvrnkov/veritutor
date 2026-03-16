class Memory:
    def __init__(self, dut, data):
        self.data = data
        self.cycle = 0
        self.dut = dut
        self.pending_requests = []
        self.latency = 5

        self.addr = getattr(dut, "emem_addr")
        self.write = getattr(dut, "emem_write")
        self.read = getattr(dut, "emem_read")
        self.read_valid = getattr(dut, "emem_read_valid")
        self.read_ready = getattr(dut, "emem_read_ready")
        self.write_valid = getattr(dut, "emem_write_valid")
        self.write_ready = getattr(dut, "emem_write_ready")

    def run(self):
        log = False
        self.read_ready.value = 0
        self.write_ready.value = 0
        if self.read_valid.value == 1:
            if log: print(f"GOT R REQ {int(self.addr.value)}")
            self.pending_requests.append({
                'addr': self.addr,
                'data': self.data[int(self.addr.value)],
                'completion_cycle': self.cycle + self.latency,
                'action': 'r'
            })
        if self.write_valid.value == 1:
            if log: print(f"GOT W REQ {int(self.addr.value)} = {self.write.value}")
            self.pending_requests.append({
                'addr': self.addr,
                'data': int(self.write.value),
                'completion_cycle': self.cycle + self.latency,
                'action': 'w'
            })
        while len(self.pending_requests) > 0 and self.pending_requests[0]['completion_cycle'] <= self.cycle:
            req = self.pending_requests.pop(0)
            if log: print(f"SERVE {req['action']} REQ [{req['addr'].value}]")
            assert(self.addr.value == req['addr'].value)
            if req['action'] == 'r':
                self.read.value = req['data']
                self.read_ready.value = 1
            else:
                self.data[int(req['addr'].value)] = req['data']
                self.write_ready.value = 1
        self.cycle += 1
