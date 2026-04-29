

locals {
    students_list = ["John", "Jane", "Jim"]
}

resource "local_file" "student_notes" {
    # list의 요소 갯수만큼 만들기
    count       = length(local.students_list)
    filename    = "${path.module}/student_note_${count.index + 1}.txt"
    content     = "Student Note ${local.students_list[count.index]}"
}

output "debug" {
    value = local_file.student_notes[*].filename
}