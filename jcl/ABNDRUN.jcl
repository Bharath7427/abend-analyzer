//ABNDRUN  JOB (ACCT),'ABEND ANALYZER',CLASS=A,MSGCLASS=X,
//             NOTIFY=&SYSUID
//*--------------------------------------------------------------*
//* SAMPLE ONLY: NOT YET RUN ON Z/OS.                            *
//* CHANGE THE JOB CARD AND YOUR.* NAMES. SEE README, "Z/OS".    *
//*                                                              *
//* RC 0 = CLEAN    4 = PROBLEMS FOUND                           *
//*    8 = SOME CODES NOT IN TABLE    16 = FILE OR TABLE ERROR   *
//*--------------------------------------------------------------*
//ANALYZE  EXEC PGM=ABNDANLZ
//STEPLIB  DD DISP=SHR,DSN=YOUR.LOADLIB
//JOBLOG   DD DISP=SHR,DSN=YOUR.SAVED.JOBLOG
//ABNDTAB  DD DISP=SHR,DSN=YOUR.ABEND.TABLE
//REPORT1  DD SYSOUT=*
//SYSOUT   DD SYSOUT=*
