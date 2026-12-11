from datetime import datetime as _datetime, time as _time
from django.utils import timezone
from django.core.exceptions import ValidationError
from django.db import models
from django.db.models.functions import Lower
from io import BytesIO
from PIL import Image, UnidentifiedImageError
from django.core.files import File


PASS_APPROVAL_CUTOFF = _time(15, 40)


def compress_image(image, quality=70, max_size=(800, 800)):
    if not image:
        return image
    if image.size > 5 * 1024 * 1024:
        raise ValidationError('Profile photos must be 5 MB or smaller.')
    try:
        with Image.open(image, formats=('JPEG', 'PNG', 'WEBP')) as source:
            if source.width * source.height > 12_000_000:
                raise ValidationError('Profile photos must be under 12 megapixels.')
            im = source.convert('RGB')
            im.thumbnail(max_size)
            buffer = BytesIO()
            im.save(buffer, 'JPEG', quality=quality)
    except (UnidentifiedImageError, OSError, Image.DecompressionBombError) as exc:
        raise ValidationError('Upload a valid JPEG, PNG, or WebP photo.') from exc
    return File(buffer, name=image.name.rsplit('.', 1)[0] + '.jpg')



class StudentAccountDeletionRequest(models.Model):
    name = models.CharField(max_length=100)
    email = models.EmailField(max_length=100)
    pending_email = models.EmailField(max_length=100, null=True, unique=True, editable=False)
    submitted_at = models.DateTimeField(auto_now_add=True)
    resolved_at = models.DateTimeField(null=True, blank=True)


class RateLimitCounter(models.Model):
    key = models.CharField(max_length=255, unique=True)
    count = models.PositiveIntegerField(default=0)
    expires_at = models.DateTimeField(db_index=True)

    class Meta:
        indexes = [
            models.Index(fields=('expires_at',), name='GateApp_rat_expires_7f6e5c_idx'),
        ]

    def __str__(self):
        return self.key

class Logintable(models.Model):
    username=models.CharField(max_length=100, null=True, blank=True, db_index=True, unique=True)
    password=models.CharField(max_length=100,null=True,blank=True)
    usertype=models.CharField(max_length=100,null=True,blank=True)
    # Kept to preserve the existing database schema and migration history.
    last_totp_step = models.PositiveBigIntegerField(default=0)
    session_version = models.PositiveBigIntegerField(default=0)

    def __str__(self):
        return self.username

class departmenttable(models.Model):
    name=models.CharField(max_length=100,null=True,blank=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(Lower('name'), name='department_name_ci_unique'),
        ]

    def __str__(self):
        return self.name

class classstable(models.Model):
    class_name=models.CharField(max_length=100,null=True,blank=True)
    admission_year=models.IntegerField(null=True,blank=True)
    department_id=models.ForeignKey(departmenttable,on_delete=models.PROTECT,null=True,blank=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(
                Lower('class_name'),
                name='class_name_ci_unique',
            ),
        ]
    
    def __str__(self):
        return self.class_name
    
    @property
    def current_year(self):
        if not self.admission_year:
            return None
        
        today = timezone.localdate()
        current_year = today.year
        current_month = today.month
        if current_month >= 6:
            academic_year = current_year
        else:
            academic_year = current_year - 1
        
        years_since_admission = academic_year - self.admission_year
        batch_current_year = years_since_admission + 1
        
        return max(1, min(4, batch_current_year))
    
    @property
    def is_graduated(self):
        if not self.current_year:
            return False
        return self.current_year > 4
    
    def get_year_label(self):
        year = self.current_year
        if not year:
            return "Unknown"
        
        year_labels = {
            1: "1st Year",
            2: "2nd Year", 
            3: "3rd Year",
            4: "4th Year"
        }
        return year_labels.get(year, "Graduated")

class studenttable(models.Model):
    name=models.CharField(max_length=100,null=True,blank=True)
    email=models.CharField(max_length=100,null=True,blank=True,db_index=True,unique=True)
    admn_no=models.IntegerField(null=True,blank=True,db_index=True,unique=True)
    phone=models.BigIntegerField(null=True,blank=True)
    LOGINID=models.ForeignKey(Logintable,on_delete=models.CASCADE,null=True,blank=True)
    
    classs=models.ForeignKey(classstable,on_delete=models.PROTECT,null=True,blank=True)
    
    Photo = models.ImageField(upload_to='profile_photos/students/', null=True, blank=True)
    
    @property
    def current_year(self):
        if not self.classs:
            return None
        return self.classs.current_year
    
    @property
    def department(self):
        if not self.classs:
            return None
        return self.classs.department_id
    
    @property
    def admission_year(self):
        if not self.classs:
            return None
        return self.classs.admission_year
    
    def get_year_label(self):
        if not self.classs:
            return "No Batch Assigned"
        return self.classs.get_year_label()
    
    def get_assigned_mentor(self):
        if not self.classs:
            return None
        try:
            assignment = class_assigntable.objects.filter(class_id=self.classs).first()
            return assignment.mentor_id if assignment else None
        except Exception:
            return None
    
    def __str__(self):
        batch_name = self.classs.class_name if self.classs else "No Batch"
        return f"{self.name} ({batch_name})"
        
    def save(self, *args, **kwargs):
        if self.pk:
            try:
                old_instance = studenttable.objects.get(pk=self.pk)
                if old_instance.Photo != self.Photo and self.Photo:
                    self.Photo = compress_image(self.Photo)
            except studenttable.DoesNotExist:
                pass
        elif self.Photo:
            self.Photo = compress_image(self.Photo)
        super().save(*args, **kwargs)


class mentortable(models.Model):
    name=models.CharField(max_length=100,null=True,blank=True)
    email=models.CharField(max_length=100,null=True,blank=True,unique=True)
    phone=models.BigIntegerField(null=True,blank=True)
    LOGINID=models.ForeignKey(Logintable,on_delete=models.CASCADE,null=True,blank=True)
    department=models.ForeignKey(departmenttable,on_delete=models.PROTECT,null=True,blank=True)
    image = models.ImageField(upload_to='profile_photos/mentors/', null=True, blank=True)

    def save(self, *args, **kwargs):
        if self.pk:
            try:
                old_instance = mentortable.objects.get(pk=self.pk)
                if old_instance.image != self.image and self.image:
                    self.image = compress_image(self.image)
            except mentortable.DoesNotExist:
                pass
        elif self.image:
            self.image = compress_image(self.image)
        super().save(*args, **kwargs)

    def __str__(self):
        return self.name


def approval_window_filter(now=None):
    local_now = timezone.localtime(now)
    local_time = local_now.time()
    if local_time >= PASS_APPROVAL_CUTOFF:
        return models.Q(pk__in=[])
    return models.Q(created_at__date=local_now.date(), time__gt=local_time)


class exitpasstable(models.Model):
    student_id=models.ForeignKey(studenttable,on_delete=models.PROTECT,null=True,blank=True)
    mentor_id=models.ForeignKey(mentortable,on_delete=models.PROTECT,null=True,blank=True)
    reason=models.TextField(max_length=100,null=True,blank=True)
    time=models.TimeField(null=True,blank=True)
    mentor_status=models.CharField(max_length=100, null=True, blank=True, db_index=True)
    security_status=models.CharField(max_length=100,null=True,blank=True,db_index=True)
    created_at=models.DateTimeField(auto_now_add=True,db_index=True)
    approved_at=models.DateTimeField(null=True,blank=True)
    scanned_at=models.DateTimeField(null=True,blank=True)
    scanned_by=models.ForeignKey('securitytable', on_delete=models.SET_NULL, null=True, blank=True, related_name='scanned_passes')  # Audit trail
    qrcode = models.ImageField(upload_to='qrcodes/', null=True, blank=True)
    reject_reason = models.TextField(null=True, blank=True)
    is_group_pass = models.BooleanField(default=False, db_index=True)

    @property
    def approval_deadline(self):
        if self.created_at is None or self.time is None:
            return None
        date = timezone.localtime(self.created_at).date()
        deadline = min(self.time, PASS_APPROVAL_CUTOFF)
        return timezone.make_aware(_datetime.combine(date, deadline))

    @property
    def approval_expired(self):
        if self.mentor_status == 'expired':
            return True
        if self.mentor_status != 'pending':
            return False
        deadline = self.approval_deadline
        return deadline is None or timezone.now() >= deadline

    @property
    def effective_mentor_status(self):
        return 'expired' if self.approval_expired else self.mentor_status

    def __str__(self):
        return f"Pass for {self.student_id.name} - Status: {self.mentor_status}, {self.security_status}"

class complainttable(models.Model):
    student_id=models.ForeignKey(studenttable,on_delete=models.PROTECT,null=True,blank=True)
    complaint=models.TextField(max_length=200,null=True,blank=True)
    reply=models.TextField(max_length=200,null=True,blank=True)
    date=models.DateField(auto_now_add=True)

class announcementtable(models.Model):
    title=models.CharField(max_length=200)
    message=models.TextField()
    is_active=models.BooleanField(default=True)
    expires_at=models.DateTimeField(null=True,blank=True)
    created_at=models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['-created_at']

    def __str__(self):
        return self.title

class securitytable(models.Model):
    name=models.CharField(max_length=100,null=True,blank=True)
    email=models.CharField(max_length=100,null=True,blank=True,unique=True)
    phone=models.BigIntegerField(null=True,blank=True)
    LOGINID=models.ForeignKey(Logintable,on_delete=models.CASCADE,null=True,blank=True)
    Photo = models.ImageField(upload_to='profile_photos/security/', null=True, blank=True)

    def __str__(self):
        return self.name
    def save(self, *args, **kwargs):
        if self.pk:
            try:
                old_instance = securitytable.objects.get(pk=self.pk)
                if old_instance.Photo != self.Photo and self.Photo:
                    self.Photo = compress_image(self.Photo)
            except securitytable.DoesNotExist:
                pass
        elif self.Photo:
            self.Photo = compress_image(self.Photo)
        super().save(*args, **kwargs)
    


class class_assigntable(models.Model):
    class_id=models.ForeignKey(classstable,on_delete=models.CASCADE,null=True,blank=True)
    
    # The mentor managing this batch
    mentor_id=models.ForeignKey(mentortable,on_delete=models.CASCADE,null=True,blank=True,)

    class Meta:
        constraints = [
            models.UniqueConstraint(
                fields=['class_id', 'mentor_id'],
                name='class_mentor_assignment_unique',
            ),
        ]
    
    def get_current_students(self):
        return studenttable.objects.filter(classs=self.class_id)
    
    def get_batch_current_year(self):
        if self.class_id:
            return self.class_id.current_year
        return None
    
    def __str__(self):
        mentor_name = self.mentor_id.name if self.mentor_id else "No Mentor"
        batch_name = self.class_id.class_name if self.class_id else "No Batch"
        return f"{mentor_name} → {batch_name}"

class dept_assigntable(models.Model):
    department_id=models.ForeignKey(departmenttable,on_delete=models.CASCADE,null=True,blank=True)
    mentor_id=models.ForeignKey(mentortable,on_delete=models.CASCADE,null=True,blank=True)
    status=models.CharField(max_length=100,null=True,blank=True)
    date=models.DateField(null=True,blank=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(
                fields=['department_id', 'mentor_id'],
                name='department_mentor_assignment_unique',
            ),
        ]
    def __str__(self):
        return f"{self.department_id} - {self.mentor_id}"

class MentorDeviceToken(models.Model):
    mentor = models.ForeignKey(mentortable, on_delete=models.CASCADE, related_name='device_tokens')
    device_token = models.CharField(max_length=255, unique=True)
    platform = models.CharField(max_length=10, choices=[('android', 'Android'), ('ios', 'iOS')])
    is_active = models.BooleanField(default=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        verbose_name = 'Mentor Device Token'
        verbose_name_plural = 'Mentor Device Tokens'
        unique_together = ('mentor', 'device_token')

    def __str__(self):
        return f"{self.mentor.name} - {self.platform} - {self.device_token[:20]}..."

class PasswordResetOTP(models.Model):
    email = models.EmailField()
    otp = models.CharField(max_length=64)
    failed_attempts = models.PositiveSmallIntegerField(default=0)
    created_at = models.DateTimeField(auto_now_add=True)
    is_used = models.BooleanField(default=False)


class PasswordResetDelivery(models.Model):
    email = models.CharField(max_length=100)
    created_at = models.DateTimeField(auto_now_add=True, db_index=True)
    leased_until = models.DateTimeField(null=True, blank=True)


class PassNotificationDelivery(models.Model):
    exit_pass = models.OneToOneField(exitpasstable, on_delete=models.CASCADE)
    created_at = models.DateTimeField(auto_now_add=True, db_index=True)
    leased_until = models.DateTimeField(null=True, blank=True)
