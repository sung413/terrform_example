resource "local_file" "student_notes" {
    count = 3 # 해당 블럭을 몇번 실행할지
    filename = "${path.module}/student_note_${count.index + 1}.txt"
    content = "Student Note ${count.index + 1}"
}

output "debug_all" {
    # 모든 파일의 이름을 배열로 가져오기
    value = local_file.student_notes[*].filename
}