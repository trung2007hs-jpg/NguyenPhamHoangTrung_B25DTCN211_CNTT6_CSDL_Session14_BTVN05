CREATE DATABASE B5;
USE B5;

CREATE TABLE Departments (
    dept_id INT PRIMARY KEY,
    dept_name VARCHAR(100)
);

CREATE TABLE Beds (
    bed_id INT PRIMARY KEY,
    dept_id INT,
    patient_id INT DEFAULT NULL, -- NULL nghĩa là giường trống
    FOREIGN KEY (dept_id) REFERENCES Departments(dept_id)
);

CREATE TABLE Appointments (
    app_id INT AUTO_INCREMENT PRIMARY KEY,
    patient_id INT,
    doctor_id INT,
    dept_id INT,
    app_time DATETIME
);

-- tìm gường trống
DELIMITER //
CREATE PROCEDURE FindAvailableBed(
    IN p_dept_id INT,
    OUT p_bed_id INT
)
BEGIN
    -- Tìm giường đầu tiên còn trống trong khoa tương ứng
    SELECT bed_id INTO p_bed_id 
    FROM Beds 
    WHERE dept_id = p_dept_id AND patient_id IS NULL 
    LIMIT 1;
END //
DELIMITER ;

-- điều phối nhập viện khẩn cấp
DELIMITER //
CREATE PROCEDURE EmergencyAdmission(
    IN p_patient_id INT,
    IN p_doctor_id INT,
    IN p_dept_id INT,
    IN p_app_time DATETIME
)
BEGIN
    DECLARE v_assigned_bed_id INT;
    DECLARE v_is_inpatient INT;
    DECLARE v_dept_exists INT;
    -- kiểm tra khoa tồn tại
    SELECT COUNT(*) INTO v_dept_exists FROM Departments WHERE dept_id = p_dept_id;
    IF v_dept_exists = 0 THEN
        SIGNAL SQLSTATE '45000' 
			SET MESSAGE_TEXT = 'Khoa không tồn tại';
    END IF;
    -- B. kiểm tra khoa nội trú
    SELECT COUNT(*) INTO v_is_inpatient FROM Beds WHERE patient_id = p_patient_id;
    IF v_is_inpatient > 0 THEN
        SIGNAL SQLSTATE '45000' 
			SET MESSAGE_TEXT = 'Bệnh nhân đang lưu trú';
    END IF;
    START TRANSACTION;
	-- 1. Tạo lịch khám
	INSERT INTO Appointments(patient_id, doctor_id, dept_id, app_time)
	VALUES (p_patient_id, p_doctor_id, p_dept_id, p_app_time);
	-- 2. Gọi Module phụ tìm giường
	CALL FindAvailableBed(p_dept_id, v_assigned_bed_id);
	-- 3. Kiểm tra kết quả từ Module phụ
	IF v_assigned_bed_id IS NULL THEN
		ROLLBACK;
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'Khoa hiện đã hết giường';
	ELSE
		-- Nếu có giường, gán bệnh nhân vào
		UPDATE Beds SET patient_id = p_patient_id WHERE bed_id = v_assigned_bed_id;
		COMMIT;
	END IF;
END //
DELIMITER ;

-- test
INSERT INTO Departments VALUES (101, 'Emergency'), (102, 'Cardiology');
INSERT INTO Beds VALUES (1, 101, NULL), (2, 101, 99), (3, 102, NULL); -- Giường 2 đã có người (99)

-- 1. Nhập viện thành công
CALL EmergencyAdmission(10, 5, 101, NOW()); 

-- 2. Bẫy bệnh nhân đang nội trú
CALL EmergencyAdmission(10, 6, 102, NOW());

-- 3. Bẫy hết giường trống
UPDATE Beds SET patient_id = 88 WHERE bed_id = 1; 
CALL EmergencyAdmission(11, 5, 101, NOW());

-- 4. Chuyển vào Khoa không tồn tại
CALL EmergencyAdmission(12, 5, 999, NOW());