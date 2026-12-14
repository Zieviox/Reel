package core

// Every edit is a list of Ops. An Op sets a record (insert or replace, by id)
// or deletes one. op_apply returns the inverse Op, so undo is free.
// Ops change only the project they get: no I/O.

Record :: union {
	Image,
	Layer,
	Cut,
	Key,
	Swap,
	Subtitle,
	Sound,
}

Op_Kind :: enum u8 {
	Set,
	Delete,
}

Op :: struct {
	kind:  Op_Kind,
	rec:   Record, // for Delete only the id and the variant (the table) count
	index: int, // Set: position in an ordered table; -1 = keep or append
}

set_op_build :: proc(rec: Record, index := -1) -> Op {
	return Op{kind = .Set, rec = rec, index = index}
}

op_apply :: proc(p: ^Project, op: Op) -> Op {
	switch r in op.rec {
	case Image:
		return table_apply(p, &p.images, r, op)
	case Layer:
		return table_apply(p, &p.layers, r, op)
	case Cut:
		return table_apply(p, &p.cuts, r, op)
	case Key:
		return table_apply(p, &p.keys, r, op)
	case Swap:
		return table_apply(p, &p.swaps, r, op)
	case Subtitle:
		return table_apply(p, &p.subtitles, r, op)
	case Sound:
		return table_apply(p, &p.sounds, r, op)
	}
	return op
}

table_apply :: proc(p: ^Project, t: ^[dynamic]$T, r: T, op: Op) -> Op {
	p.next_id = max(p.next_id, r.id + 1)
	i := table_index_find(t[:], r.id)
	if op.kind == .Delete {
		if i < 0 {
			return op
		}
		old := t[i]
		ordered_remove(t, i)
		return set_op_build(old, i)
	}
	if i < 0 {
		inject_at(t, op.index < 0 ? len(t) : min(op.index, len(t)), r)
		return Op{kind = .Delete, rec = r, index = -1}
	}
	old := t[i]
	t[i] = r
	if op.index >= 0 && op.index != i {
		ordered_remove(t, i)
		inject_at(t, min(op.index, len(t)), r)
	}
	return set_op_build(old, i)
}

table_index_find :: proc(t: []$T, id: Id) -> int {
	for r, i in t {
		if r.id == id {
			return i
		}
	}
	return -1
}

// ops_apply applies a list in order and returns the undo list (inverse order).
ops_apply :: proc(p: ^Project, ops: []Op, allocator := context.allocator) -> []Op {
	undo := make([]Op, len(ops), allocator)
	for op, i in ops {
		undo[len(ops) - 1 - i] = op_apply(p, op)
	}
	return undo
}

// History holds undo and redo lists. Each entry is one user action.
History :: struct {
	undo: [dynamic][]Op,
	redo: [dynamic][]Op,
}

// edit_apply applies one user action and owns `ops` (it frees them).
edit_apply :: proc(p: ^Project, h: ^History, ops: []Op) {
	defer delete(ops)
	if len(ops) == 0 {
		return
	}
	append(&h.undo, ops_apply(p, ops))
	history_list_delete(&h.redo)
}

undo_apply :: proc(p: ^Project, h: ^History) -> bool {
	return history_move(p, &h.undo, &h.redo)
}

redo_apply :: proc(p: ^Project, h: ^History) -> bool {
	return history_move(p, &h.redo, &h.undo)
}

// history_move applies the newest entry of `from` and stores its inverse in `to`.
history_move :: proc(p: ^Project, from, to: ^[dynamic][]Op) -> bool {
	if len(from) == 0 {
		return false
	}
	ops := pop(from)
	append(to, ops_apply(p, ops))
	delete(ops)
	return true
}

history_list_delete :: proc(list: ^[dynamic][]Op) {
	for ops in list {
		delete(ops)
	}
	clear(list)
}

history_delete :: proc(h: ^History) {
	history_list_delete(&h.undo)
	history_list_delete(&h.redo)
	delete(h.undo)
	delete(h.redo)
}
