"""
URL configuration for Gate project.

The `urlpatterns` list routes URLs to views. For more information please see:
    https://docs.djangoproject.com/en/4.2/topics/http/urls/
Examples:
Function views
    1. Add an import:  from my_app import views
    2. Add a URL to urlpatterns:  path('', views.home, name='home')
Class-based views
    1. Add an import:  from other_app.views import Home
    2. Add a URL to urlpatterns:  path('', Home.as_view(), name='home')
Including another URLconf
    1. Import the include() function: from django.urls import include, path
    2. Add a URL to urlpatterns:  path('blog/', include('blog.urls'))
"""
from django.contrib import admin
from django.urls import path,include
from django.views.generic import TemplateView
from .views import *
urlpatterns = [
    path('sw.js', TemplateView.as_view(template_name='sw.js', content_type='application/javascript'), name='sw.js'),
    path('manifest.json', TemplateView.as_view(template_name='manifest.json', content_type='application/json'), name='manifest.json'),
    path('', LoginPage.as_view(), name='landing'),
    path('privacy/', PrivacyPolicy.as_view(), name='privacy'),
    path('account-deletion/', RequestStudentAccountDeletion.as_view(), name='request_account_deletion'),
    path('AccountDeletionRequests', ManageAccountDeletionRequests.as_view(), name='account_deletion_requests'),
    path('login/', LoginPage.as_view(), name='LoginPage'),
    path('ForgotPassword', ForgotPasswordWeb.as_view(), name='ForgotPassword'),
    path('ResetPassword', ResetPasswordWeb.as_view(), name='ResetPassword'),
    path('StudentVerificationPending', StudentVerificationPending.as_view(), name='student_verification_pending'),
    path('StudentVerificationRejected', StudentVerificationRejected.as_view(), name='StudentVerificationRejected'),
   path('VerifyStudent',VerifyStudent.as_view(),name='verify_student'),
   path('AdminAddStudent',AdminAddStudent.as_view(),name='admin_add_student'),
   path('Logout',Logout.as_view(),name='logout'),
   path('EditStudent/<int:id>',EditStudent.as_view(),name='edit_student'),
   path('AcceptStudent/<int:lid>',AcceptStudent.as_view(),name='accept_student'),
   path('RejectStudent/<int:lid>',RejectStudent.as_view(),name='reject_student'),
   path('DeleteStudent/<int:id>',DeleteStudent.as_view(),name='delete_student'),
   path('ManageMentor',ManageMentor.as_view(),name='mng_mntr'),
   path('EditMentor/<int:id>',EditMentor.as_view(),name='edit_mentor'),
   path('DeleteMentor/<int:id>',DeleteMentor.as_view(),name='delete_mentor'),
   path('ManageDepartment',ManageDepartment.as_view(),name='mng_dep'),
   path('DeleteDepartment/<int:id>',DeleteDepartment.as_view(),name='delete_department'),
   path('AssignDepartment',AssignDepartment.as_view(),name='assn_dep'),
   path('DeleteAssignDept/<int:id>',DeleteAssignDept.as_view(),name='DeleteAssignDept'),
    path('Pass',Pass.as_view(),name='pass'),
    path('export-pass-pdf/',ExportPassPDF.as_view(), name='export_pass_pdf'),
    path('ComplaintManage',ComplaintManage.as_view(),name='complaint_mng'),
    path('SendReply/<int:id>',SendReply.as_view(),name='send_reply'),
    path('ManageAnnouncements', ManageAnnouncements.as_view(), name='manage_announcements'),
    path('AddAnnouncement', AddAnnouncement.as_view(), name='add_announcement'),
    path('DeleteAnnouncement/<int:id>', DeleteAnnouncement.as_view(), name='delete_announcement'),
    path('ManageSecurity',ManageSecurity.as_view(),name='mng_security'),
    path('ManageClass',ManageClass.as_view(),name='mng_class'),
    path('DeleteClass/<int:id>',DeleteClass.as_view(),name='delete_class'),
    path('AssignClass',AssignClass.as_view(),name='AssignClass'),
    path('DeleteAssignClass/<int:id>',DeleteAssignClass.as_view(),name='DeleteAssignClass'),
    path('HomePage',HomePage.as_view(),name='homepage'),
    path('AddMentor',AddMentor.as_view(),name='add_mntr'),
    path('AddDepartment',AddDepartment.as_view(),name='add_dep'),
    path('AddSecurity',AddSecurity.as_view(),name='add_security'),
    path('EditSecurity/<int:id>',EditSecurity.as_view(),name='edit_security'),
    path('DeleteSecurity/<int:id>',DeleteSecurity.as_view(),name='delete_security'),
    path('AddClass',AddClass.as_view(),name='add_class'),
    path('UploadImage/<int:s_id>',UploadImage.as_view(),name='UploadImage'),
    path('MntrHome',MntrHome.as_view(),name='MntrHome'),
    path('VerifyStudentMentor',VerifyStudentMentor.as_view(),name='verify_student_mentor'),
    path('MentorProfileUpdate',MentorProfileUpdate.as_view(),name='mentor_profile_update'),
    path('MentorGroupPassCreate',MentorGroupPassCreate.as_view(),name='MentorGroupPassCreate'),
    path('MentorAnalytics',MentorAnalyticsView.as_view(),name='MentorAnalytics'),
    path('MentorAnalyticsExportCSV',MentorAnalyticsExportCSVView.as_view(),name='MentorAnalyticsExportCSV'),
    path('MentorPendingPasses',MentorPendingPasses.as_view(),name='MentorPendingPasses'),
    path('MentorApprovedPasses',MentorApprovedPasses.as_view(),name='MentorApprovedPasses'),
    path('StudentHome', StudentHome.as_view(), name='StudentHome'),
    path('StudentNewPass', StudentNewPass.as_view(), name='StudentNewPass'),
    path('StudentComplaint', StudentComplaint.as_view(), name='StudentComplaint'),
    path('StudentAnnouncements', StudentAnnouncements.as_view(), name='StudentAnnouncements'),
    path('StudentMyPasses', StudentMyPasses.as_view(), name='StudentMyPasses'),
    path('WebGenerateQRCode/<str:token>', WebGenerateQRCode.as_view(), name='WebGenerateQRCode'),
    path('WebCheckPassStatus/<str:token>', WebCheckPassStatus.as_view(), name='WebCheckPassStatus'),
    
    # === SECURITY PORTAL ===
    path('SecurityHome', SecurityHome.as_view(), name="SecurityHome"),
    path('SecurityScanPass', SecurityScanPass.as_view(), name="SecurityScanPass"),
    path('WebGetPassDetails', WebGetPassDetails.as_view(), name="WebGetPassDetails"),
    path('SecurityGroupPass', SecurityGroupPass.as_view(), name="SecurityGroupPass"),

    # ==========================
    path('StudentRegister', StudentRegister.as_view(), name='StudentRegister'),


########################API#############################

    path('api/role-page/<slug:page>/', MobileRolePage.as_view()),
    path('api/mentor/students/', MobileMentorStudents.as_view()),
    path('api/mentor/students/<int:student_id>/', MobileMentorStudents.as_view()),
    path('api/mentor/profile/', MobileMentorProfile.as_view()),
    path('api/mentor/approved-passes/', MobileMentorApprovedPasses.as_view()),
    path('api/mentor/approved-passes/<int:pass_id>/revoke/', MobileMentorApprovedPasses.as_view()),
    path('api/mentor/analytics.csv', MobileMentorCSV.as_view()),
    path('api/security/recent-scans/', SecurityRecentScansAPI.as_view()),
    path('UserReg',UserReg_api.as_view(),name='userreg'), 
    path('LoginpageAPI',LoginpageAPI.as_view(),name='loginpageapi'),
    path('auth/refresh/', WebTokenRefresh.as_view(), name='web_token_refresh'),
    path('ApplypassAPI/<int:lid>',ApplypassAPI.as_view(),name='applypassapi'),
    path('StudentInfo_api/<int:lid>',StudentInfo_api.as_view(),name='StudentInfo_api'),
    path('ViewcomplaintAPI/<int:lid>',ViewcomplaintAPI.as_view(),name='viewcomplaint_api'),
    path('ExitPassTimelineAPI/<int:lid>/', ExitPassTimelineAPI.as_view()),
    
################################################################################
    path('Mentorinfo_api/<int:lid>',Mentorinfo_api.as_view()),
    path('MentorDashboardStatsAPI/<int:lid>', MentorDashboardStatsAPI.as_view()),
    path('Pendingpass_api/<int:lid>',Pendingpass_api.as_view()),
    path('approve',ApproveExitPassAPI.as_view()),
    path("reject", RejectExitPassAPI.as_view()),
    path("StudentListAPI/<int:lid>", StudentListAPI.as_view()),
    path('GroupPassAPI/<int:lid>', GroupPassAPI.as_view()),
    path("MentorPassAnalytics/<int:lid>", getallpasses.as_view()),
    path('MentorExitReportAPI/<int:lid>', MentorExitReportAPI.as_view()),
    path('SecurityApprovedPassAPI/<int:lid>', SecurityApprovedPassAPI.as_view()),
    path('Securityinfo_api/<int:lid>',Securityinfo_api.as_view()),
    path('ForgetPassword',ForgetPassword.as_view()),
    path('api/password/reset/', ResetPasswordAPI.as_view()),
    path('AcceptPass',AcceptPass.as_view()),
    path('RejectPass',RejectPass.as_view()),
    path('ping', PingAPI.as_view()),
    path('Approvepassadmin/<int:id>',Approvepassadmin.as_view(),name='approve_pass_admin'),
    path('Rejectpassadmin/<int:id>',Rejectpassadmin.as_view(),name='reject_pass_admin'),
    path('CheckPassStatus', CheckPassStatus.as_view()),
    path('GenerateQRCode', GenerateQRCodeAPI.as_view()),
    path('SecurityGroupPassListAPI', SecurityGroupPassListAPI.as_view()),
    path('ProceedGroupPassAPI', ProceedGroupPassAPI.as_view()),
    path('register_device_token/', RegisterDeviceTokenAPI.as_view()),
    path('update_device_token/', UpdateDeviceTokenAPI.as_view()),
    path('delete_device_token/', DeleteDeviceTokenAPI.as_view()),
    path('ViewannouncementAPI', ViewannouncementAPI, name='ViewannouncementAPI'),



]
