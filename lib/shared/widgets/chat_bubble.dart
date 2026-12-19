import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../data/models/message_model.dart';

class ChatBubble extends StatelessWidget {
  const ChatBubble({super.key, required this.message});
  final MessageModel message;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: 26.w, vertical: 14.h),
    child: Column(
      crossAxisAlignment: message.isMe
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        if (!message.isMe && message.senderName != null)
          Padding(
            padding: EdgeInsets.only(bottom: 6.h),
            child: Text(
              message.senderName!,
              style: TextStyle(fontSize: 10.sp, color: const Color(0xFFADB1BA)),
            ),
          ),
        Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * .73,
          ),
          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 12.h),
          decoration: BoxDecoration(
            color: message.isMe ? const Color(0xFF2563EB) : Colors.white,
            border: message.isMe
                ? null
                : Border.all(color: const Color(0xFFE5E7EB)),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(20.r),
              topRight: Radius.circular(20.r),
              bottomLeft: Radius.circular(20.r),
              bottomRight: Radius.circular(message.isMe ? 2.r : 20.r),
            ),
            boxShadow: message.isMe
                ? null
                : const [
                    BoxShadow(
                      color: Color(0x08000000),
                      blurRadius: 3,
                      offset: Offset(0, 1),
                    ),
                  ],
          ),
          child: Text(
            message.text,
            style: TextStyle(
              color: message.isMe ? Colors.white : const Color(0xFF1F2937),
              fontSize: 14.sp,
              fontFamily: 'Inter',
              height: 1.5,
            ),
          ),
        ),
        SizedBox(height: 5.h),
        Text(
          message.isSentByAi ? 'Sent by AI · ${message.time}' : message.time,
          style: TextStyle(fontSize: 10.sp, color: const Color(0xFFADB1BA)),
        ),
      ],
    ),
  );
}
