
# local_file을 이용해서 ansible.cfg 파일 생성
resource "local_file" "ansible_config" {
    # path.module은 현재 작업 디렉토리의 경로를 반환한다.
    filename = "${path.module}/ansible.cfg"
    content = <<-EOF
        [defaults]
        # 인벤토리 파일의 위치(yml로 만들예장)
        inventory = ./inventory.yml
        # 새로운 서버 접속 시 yes/no 확인 과정 생략
        host_key_checking = False
    EOF
}

# 결과 확인용 메세지
output "debug" {
    value = "생성 경로: ${local_file.ansible_config.filename}"
}