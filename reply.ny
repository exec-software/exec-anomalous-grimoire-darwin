module anomalous_darwin_system

pub fn exec_anomalous_darwin_write_result(value: i64, carry: i64, slot: ptr<i32>) -> i64
    if carry != 0 then
        slot[0] = value as i32
        return -1
    end if
    return value
end fn
